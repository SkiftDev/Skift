#import "SkiftTap.h"
#import <MediaToolbox/MediaToolbox.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#include <mutex>
#include <unordered_set>
#include "SkiftParams.hpp"

namespace {
struct Player {
    std::atomic<float> pitch{1};
};
struct Tap {
    std::shared_ptr<Player> player;
    std::unique_ptr<skift::Render> render;
    unsigned channels = 0;
    bool planar = false;
    uint64_t revision = 1;
    bool pending = false;
    bool reported = false;
    std::atomic<unsigned> renderedBlocks{0};
};

// Control calls and prepare/unprepare serialize lifetime and submission.
// Only the tap callback consumes the engine queue. It never takes this lock.
std::mutex control;
std::unordered_set<Tap*> active;
soundlab::Parameters params;
NSDictionary *snapshot;
char tokenKey;

void flushUpdates() {
    std::lock_guard<std::mutex> guard(control);
    bool retry = false;
    for (auto *tap : active) {
        if (!tap->pending) continue;
        auto result = tap->render->engine.submit(params, ++tap->revision);
        tap->pending = result == soundlab::Result::Busy;
        retry |= tap->pending;
        if (result == soundlab::Result::Invalid) NSLog(@"Skift DSP rejected parameters");
    }
    static bool scheduled = false;
    if (retry && !scheduled) {
        scheduled = true;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            scheduled = false;
            flushUpdates();
        });
    }
}

Tap *state(MTAudioProcessingTapRef tap) {
    return static_cast<Tap*>(MTAudioProcessingTapGetStorage(tap));
}
void initialize(MTAudioProcessingTapRef, void *info, void **storage) { *storage = info; }
void unprepare(MTAudioProcessingTapRef ref) {
    std::lock_guard<std::mutex> guard(control);
    auto *t = state(ref);
    active.erase(t);
    t->render.reset();
}
void finalize(MTAudioProcessingTapRef ref) {
    unprepare(ref);
    delete state(ref);
}
void prepare(MTAudioProcessingTapRef ref, CMItemCount, const AudioStreamBasicDescription *f) {
    unprepare(ref);
    auto *t = state(ref);
    t->channels = f->mChannelsPerFrame;
    t->planar = f->mFormatFlags & kAudioFormatFlagIsNonInterleaved;
    if (f->mFormatID != kAudioFormatLinearPCM || !(f->mFormatFlags & kAudioFormatFlagIsFloat)
        || f->mBitsPerChannel != 32 || t->channels < 1 || t->channels > 2 ||
        f->mBytesPerFrame != sizeof(float)*(t->planar ? 1 : t->channels)) {
        NSLog(@"Skift DSP unavailable for this PCM format");
        return;
    }
    std::lock_guard<std::mutex> guard(control);
    try {
        t->render = std::make_unique<skift::Render>(int(f->mSampleRate),params);
        t->pending = false;
        t->reported = false;
        t->renderedBlocks.store(0);
        active.insert(t);
        NSLog(@"Skift DSP prepared at %.0f Hz, %u channels",f->mSampleRate,t->channels);
    } catch (const std::exception& e) {
        NSLog(@"Skift DSP prepare failed: %s",e.what());
    }
}
void process(MTAudioProcessingTapRef ref, CMItemCount requested, MTAudioProcessingTapFlags,
             AudioBufferList *buffers, CMItemCount *count, MTAudioProcessingTapFlags *flags) {
    if (MTAudioProcessingTapGetSourceAudio(ref,requested,buffers,flags,nullptr,count) != noErr) {
        *count = 0;
        return;
    }
    Tap *t = state(ref);
    if (!t->render || *count <= 0 || buffers->mNumberBuffers != (t->planar ? t->channels : 1)) return;
    int stride = t->planar ? 1 : t->channels;
    for (unsigned i=0; i<buffers->mNumberBuffers; ++i) {
        auto& b = buffers->mBuffers[i];
        if (!b.mData || b.mDataByteSize < *count*stride*sizeof(float)) return;
    }
    auto *left = static_cast<float*>(buffers->mBuffers[0].mData);
    float *right = t->channels == 1 ? nullptr : t->planar ?
        static_cast<float*>(buffers->mBuffers[1].mData) : left+1;
    if (*flags & kMTAudioProcessingTapFlag_StartOfStream) t->render->clear.store(true);
    t->render->process(left,right,stride,int(*count),t->player->pitch.load());
    t->renderedBlocks.fetch_add(1,std::memory_order_relaxed);
}

void install(AVPlayerItem *item, AVAssetTrack *track, CMPersistentTrackID mixID,
             std::shared_ptr<Player> player) {
    auto *t = new Tap{player};
    MTAudioProcessingTapCallbacks callbacks = {
        kMTAudioProcessingTapCallbacksVersion_0,t,initialize,finalize,prepare,unprepare,process
    };
    MTAudioProcessingTapRef ref = nullptr;
    OSStatus status = MTAudioProcessingTapCreate(kCFAllocatorDefault,&callbacks,
        kMTAudioProcessingTapCreationFlag_PostEffects,&ref);
    if (status != noErr) {
        delete t;
        NSLog(@"Skift DSP tap creation failed: %d",int(status));
        return;
    }
    AVMutableAudioMixInputParameters *input =
        [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    if (!track) input.trackID = mixID;
    input.audioTapProcessor = ref;
    CFRelease(ref);
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[input];
    item.audioMix = mix;
}
}

@implementation SkiftTap {
    std::shared_ptr<Player> _player;
}
- (instancetype)init {
    if ((self = [super init])) _player = std::make_shared<Player>();
    return self;
}
- (void)setPitchRatio:(double)ratio {
    if (std::isfinite(ratio)) _player->pitch.store(float(std::clamp(ratio,.25,4.)));
}
+ (void)registerChannel:(NSObject<FlutterBinaryMessenger> *)messenger {
    FlutterMethodChannel *channel = [FlutterMethodChannel
        methodChannelWithName:@"com.skift.app/sound_lab_dsp" binaryMessenger:messenger];
    [channel setMethodCallHandler:^(FlutterMethodCall *call, FlutterResult result) {
        if ([call.method isEqual:@"beginPauseTail"]) {
            // AVPlayer cannot render a drain after pausing its clock.
            result(@NO);
            return;
        }
        if ([call.method isEqual:@"clearBuffers"] || [call.method isEqual:@"cancelPauseTail"]) {
            if ([call.method isEqual:@"clearBuffers"] || [call.arguments[@"clearBuffers"] boolValue]) {
                std::lock_guard<std::mutex> guard(control);
                for (auto *t : active) t->render->clear.store(true);
            }
            result(@YES);
            return;
        }
        if ([call.method isEqual:@"updateParams"]) {
            snapshot = [call.arguments copy];
        } else if ([call.method isEqual:@"setVolumeBoost"]) {
            NSMutableDictionary *next = [snapshot mutableCopy] ?: [NSMutableDictionary dictionary];
            next[@"volumeBoost"] = call.arguments[@"volumeBoost"];
            snapshot = next;
        } else {
            result(FlutterMethodNotImplemented);
            return;
        }
        auto next = skift::decode(snapshot);
        {
            std::lock_guard<std::mutex> guard(control);
            params = next;
            for (auto *t : active) t->pending = true;
        }
        flushUpdates();
        // Report the first observed render from the control thread.
        {
            std::lock_guard<std::mutex> guard(control);
            for (auto *t : active) {
                unsigned blocks = t->renderedBlocks.load(std::memory_order_relaxed);
                if (blocks && !t->reported) {
                    t->reported = true;
                    NSLog(@"Skift DSP processing confirmed (%u blocks)",blocks);
                }
            }
        }
        result(@YES);
    }];
}
- (void)attach:(AVPlayerItem *)item {
    if (!item || item.audioMix || objc_getAssociatedObject(item,&tokenKey)) return;
    NSObject *token = [NSObject new];
    objc_setAssociatedObject(item,&tokenKey,token,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Newer AVFoundation exposes an aggregate mix track including unprotected HLS.
    // Resolve the exported constant at runtime to retain older SDK compatibility.
    auto mixID = static_cast<const CMPersistentTrackID*>(dlsym(RTLD_DEFAULT,"AVAudioMixInputParametersTrackMixID"));
    if (mixID) {
        install(item,nil,*mixID,_player);
        return;
    }
    AVAsset *asset = item.asset;
    __weak AVPlayerItem *weakItem = item;
    [asset loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^{
        AVAssetTrack *track = [asset statusOfValueForKey:@"tracks" error:nullptr] == AVKeyValueStatusLoaded ?
            [asset tracksWithMediaType:AVMediaTypeAudio].firstObject : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            AVPlayerItem *current = weakItem;
            if (!current || objc_getAssociatedObject(current,&tokenKey) != token) return;
            if (!track) {
                NSLog(@"Skift DSP unavailable: no accessible audio track (possibly HLS)");
                return;
            }
            install(current,track,0,self->_player);
        });
    }];
}
- (void)detach:(AVPlayerItem *)item {
    if (!item || !objc_getAssociatedObject(item,&tokenKey)) return;
    objc_setAssociatedObject(item,&tokenKey,nil,OBJC_ASSOCIATION_ASSIGN);
    item.audioMix = nil;
}
@end

#import "include/just_audio/JustAudioPlugin.h"

@interface SkiftTap : NSObject
+ (void)registerChannel:(NSObject<FlutterBinaryMessenger> *)messenger;
- (void)attach:(AVPlayerItem *)item;
- (void)detach:(AVPlayerItem *)item;
- (void)setPitchRatio:(double)ratio;
@end

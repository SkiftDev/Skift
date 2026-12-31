#import "../packages/just_audio/darwin/just_audio/Sources/just_audio/SkiftParams.hpp"
#include <cassert>

int main() {
    @autoreleasepool {
        NSDictionary *payload = @{
            @"spatial8d": @YES, @"orbit8dSpeedHz": @0.3, @"reverbWet": @0.35,
            @"toneEnabled": @YES, @"bassNorm": @0.65, @"bassFreqHz": @95,
            @"eqEnabled": @YES, @"graphicBandCount": @5,
            @"graphicBands": @[@6,@3,@0,@0,@1],
            @"autoEqFilters": @[@{@"type":@"low_shelf", @"freqHz":@120,
                @"gainDb":@3, @"q":@0.7, @"channel":@"left"}],
            @"limiterEnabled": @YES, @"volumeBoost": @1.5
        };
        auto p = skift::decode(payload);
        assert(p.effects.orbit == .3 && p.effects.wet == .35);
        assert(p.tone.enabled && p.tone.bassNorm == .65);
        assert(p.eqEnabled && p.graphic.count == 5 && p.graphic.gains[0] == .4);
        assert(p.correction.count == 1 && p.correction.bands[0].gainDb == 3);
        assert(p.correction.bands[0].route == soundlab::Route::Left);
        assert(p.effects.limiter && p.masterMb > 0);
        skift::Render dsp(44100,p);
        auto user = skift::decode(@{@"eqEnabled":@YES, @"eqMode":@"parametric",
            @"parametricBands":@[@{@"type":@"peaking", @"freqHz":@800, @"gainDb":@6}]});
        assert(user.user.count == 1 && user.user.bands[0].gainNorm == .4);
        assert(dsp.engine.submit(user,2) == soundlab::Result::Accepted);
        assert(skift::decode(@{@"masterBypass":@YES}).bypass);
        assert(skift::decode(@{@"liveBroadcastBypass":@YES}).bypass);
    }
}

#pragma once
#import <Foundation/Foundation.h>
#include "SkiftRender.hpp"

namespace skift {
inline soundlab::Parameters decode(NSDictionary *d) {
    using namespace soundlab;
    Parameters p;
    auto number = [](id v, double fallback = 0.) {
        return [v isKindOfClass:NSNumber.class] && std::isfinite([v doubleValue])
            ? [v doubleValue] : fallback;
    };
    auto get = [&](NSString *key, double fallback = 0.) { return number(d[key],fallback); };
    auto eq = [&](NSString *key, NSString *value) { return [d[key] isEqual:value]; };
    p.bypass = get(@"masterBypass") || get(@"liveBroadcastBypass");
    p.eqEnabled = get(@"eqEnabled");
    p.mode = eq(@"eqMode",@"parametric") ? Mode::Parametric : Mode::Graphic;
    p.autoPreamp = get(@"autoPreamp");
    p.dspBorderGain = get(@"dspBorderGain",1);
    p.preampMb = 100*get(@"preampDb");
    p.autoEqMb = 100*get(@"autoEqPreampDb");
    p.replayGainMb = 100*get(@"replayGainDb");
    p.noDvcHeadroomMb = 100*get(@"noDvcHeadroomDb");
    double boost = std::clamp(get(@"volumeBoost",1),1.,2.);
    p.masterMb = std::clamp(100*get(@"masterVolumeDb")+2000*std::log10(boost),-20000.,1000.);
    auto& t = p.tone;
    t.enabled = get(@"toneEnabled");
    t.bassNorm = get(@"bassNorm");
    t.trebleNorm = get(@"trebleNorm");
    t.bassHz = get(@"bassFreqHz",90);
    t.trebleHz = get(@"trebleFreqHz",10000);
    t.bassQ = get(@"bassQ",.8);
    t.trebleQ = get(@"trebleQ",.6);
    auto& g = p.graphic;
    g.count = std::clamp(int(get(@"graphicBandCount",10)),5,32);
    g.custom = get(@"graphicCustom");
    g.firstHz = get(@"graphicStartHz",31);
    g.lastHz = get(@"graphicEndHz",16000);
    NSArray *gains = d[@"graphicBands"];
    if (gains.count != NSUInteger(g.count)) gains = d[@"eqBands"];
    for (NSUInteger i=0; i<gains.count && i<32; ++i)
        g.gains[i] = std::clamp(number(gains[i])/15.,-1.,1.);
    auto bank = [&](Bank& target, NSArray *bands, bool correction) {
        NSArray *types = @[@"low_pass",@"high_pass",@"band_pass",@"peaking",
                           @"low_shelf",@"high_shelf",@"band_pass_apo",@"notch"];
        for (NSDictionary *row in bands) {
            if (target.count >= maxBands) break;
            auto& b = target.bands[target.count++];
            NSUInteger index = [types indexOfObject:row[@"type"] ?: @""];
            b.type = index == NSNotFound ? Filter::PK : Filter(index);
            b.hz = number(row[@"freqHz"],1000);
            b.q = number(row[@"q"],1);
            b.enabled = number(row[@"enabled"],1);
            b.useRawGainDb = correction;
            b.gainDb = number(row[@"gainDb"]);
            b.gainNorm = std::clamp(b.gainDb/15.,-1.,1.);
            b.route = [row[@"channel"] isEqual:@"left"] ? Route::Left :
                      [row[@"channel"] isEqual:@"right"] ? Route::Right : Route::Stereo;
            b.id = uint32_t([row[@"id"] hash]);
        }
    };
    bank(p.user,d[@"parametricBands"],false);
    bank(p.correction,d[@"autoEqFilters"],true);
    p.sweep.enabled = d[@"filterType"] && !eq(@"filterType",@"off");
    p.sweep.type = eq(@"filterType",@"highpass") ? Filter::HP :
        eq(@"filterType",@"bandpass") ? Filter::BP :
        eq(@"filterType",@"notch") ? Filter::Notch : Filter::LP;
    p.sweep.hz = 20*std::pow(1000.,get(@"filterCutoffNorm"));
    p.sweep.q = get(@"filterResonanceQ",1);
    auto& e = p.effects;
    e.limiter = get(@"limiterEnabled") || boost>1;
    e.thresholdDb = get(@"limiterThresholdDb");
    e.scaledLimiterThreshold = get(@"scaledLimiterThreshold");
    e.width = std::min(3.,get(@"stereoWidth",1)+2*get(@"stereoExpander"));
    e.monoBassHz = get(@"monoBassHz");
    e.centerDb = get(@"centerFocusDb");
    e.balance = get(@"stereoPan");
    e.constantPower = eq(@"panLaw",@"constantPower");
    e.mono = get(@"monoDownmix");
    e.swap = get(@"swapChannels");
    e.monoSource = eq(@"monoMode",@"left") ? 1 : eq(@"monoMode",@"right") ? 2 :
        (eq(@"monoMode",@"side") || eq(@"monoMode",@"difference")) ? 3 : 0;
    e.room = eq(@"reverbSpace",@"auditorium") || eq(@"reverbSpace",@"cathedral")
        ? Room::Auditorium : eq(@"reverbSpace",@"hall") ? Room::Hall : Room::Studio;
    e.wet = get(@"reverbWet");
    e.roomSize = get(@"roomSize",1);
    e.reverbWidth = get(@"reverbWidth",1);
    e.decaySec = get(@"reverbDecay",1.2);
    e.dampingHz = get(@"reverbHfDampingHz",8000);
    e.preDelayMs = get(@"reverbPreDelayMs",12);
    e.drive = get(@"overdrive");
    e.crush = get(@"bitcrusher");
    e.chorus = get(@"chorusMix");
    e.chorusHz = get(@"chorusRateHz",1);
    e.wobble = get(@"tapeWobble");
    e.crackle = get(@"vinylCrackle");
    e.gate = get(@"stutterDepth");
    e.gateHz = get(@"stutterRateHz",8);
    e.gateShape = eq(@"stutterShape",@"sine") ? 1 : eq(@"stutterShape",@"triangle") ? 2 : 0;
    e.pan = get(@"autoPanDepth");
    e.panHz = get(@"autoPanRateHz",.25);
    e.orbit = get(@"spatial8d") ? get(@"orbit8dSpeedHz",.14) : 0;
    e.echo = get(@"delayMix");
    e.echoMs = get(@"delayTimeMs",320);
    e.echoHz = get(@"delayToneHz",4500);
    e.feedback = get(@"delayFeedback",.4);
    e.pingPong = get(@"delayPingPong",1);
    e.crossfeed = get(@"crossfeedLevel");
    e.crossfeedHz = eq(@"crossfeedPreset",@"jmeier") ? 650 : 700;
    e.crossfeedDelay = eq(@"crossfeedPreset",@"cmoy") ? .00025 : .0003;
    e.compressor = get(@"compMix");
    e.compThreshold = get(@"compThresholdDb",-18);
    e.ratio = get(@"compRatio",4);
    e.makeup = get(@"compMakeupDb");
    e.attackMs = get(@"compAttackMs",10);
    e.releaseMs = get(@"compReleaseMs",180);
    return p;
}
}

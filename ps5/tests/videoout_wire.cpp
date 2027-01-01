// SPDX-License-Identifier: GPL-3.0-or-later
// Model an ideal RGB8 HDMI transmitter downstream of the actual prepared
// renderer. Packet insertion here is software only, outside libSceVideoOut.
#include "pleazyng/dv_output.hpp"
#include "pleazyng/videoout_report.hpp"
#include "edid.hpp"
#include "icc_fixture.hpp"
#include "icc_loopback.hpp"
#include <cassert>
#include <fstream>
#include <iostream>

extern "C" void wire_open();
extern "C" plz_probe_link wire_sample();
extern "C" int wire_flip(const uint32_t*,uint32_t*,int64_t,unsigned,int);
extern "C" void wire_close();
extern "C" void wire_late();
extern "C" void wire_deny(int);
extern "C" void wire_register_only();

using namespace plzdv;

static void packet(std::ostream& out,const Island& words,bool first){
    out<<"[";
    bool comma=false;
    for(auto clock:encodeTerc4(words,first)){
        if(comma)out<<",";
        out<<"["<<clock[0]<<","<<clock[1]<<","<<clock[2]<<"]";
        comma=true;
    }
    out<<"]";
}

static void check_report(plz_link_report r){
    assert(outputTiming(r.active)=="3840 x 2160  /  59.940 Hz  /  VIC 97");
    r.requested=1;r.requestedRefresh=13;r.flips=32;
    r.settled=r.active;
    assert(std::string(rateStatus(r))=="Different rate");
    r.probe={r.active,r.active,37,UINT64_C(9007199254740993)};
    for(int attempt=0;attempt<3;attempt++){
        if(attempt==1)r.probe.before.mode.depth++;
        cJSON *root=cJSON_CreateObject();
        writeLink(root,r,attempt==2?38:37,97);
        auto get=[](cJSON *o,const char *k){return cJSON_GetObjectItemCaseSensitive(o,k);};
        auto link=get(root,"videoOutLink");
        assert(link && !get(link,"dolbyVsifSubmitted")->valueint);
        auto marker=get(link,"compatibilityMarker");
        if(attempt==2)assert(!marker && !get(link,"afterFlip"));
        else{
            assert(marker && std::string(marker->valuestring)=="9007199254740993");
            assert(get(link,"referenceTimingMatches")->valueint==(attempt==0));
        }
        cJSON_Delete(root);
    }
}

extern "C" void wire_compatibility(uint64_t,int64_t,const uint8_t*,int);
extern "C" void wire_analyzer(uint64_t,int64_t,const uint8_t*,int,uint32_t*);
static void sequence_test(const StandardDvMetadata& m,const uint16_t *yuv){
    auto edid=fixture::standard();
    auto live=parseEdid(edid.data(),edid.size());
    struct TestMetadata {
        AVDOVIMetadata md;
        AVDOVIRpuDataHeader head;
        AVDOVIColorMetadata color;
        AVDOVIDmData levels[2];
    } f{};
    f.md.header_offset=offsetof(TestMetadata,head);
    f.md.color_offset=offsetof(TestMetadata,color);
    f.md.ext_block_offset=offsetof(TestMetadata,levels);
    f.md.ext_block_size=sizeof(f.levels[0]);
    f.md.num_ext_blocks=1;
    f.head.vdr_bit_depth=12;
    f.head.bl_bit_depth=f.head.el_bit_depth=10;
    f.color.signal_bit_depth=12;f.color.signal_full_range_flag=1;f.color.signal_eotf=UINT16_MAX;
    f.color.source_min_pq=m.source_min_pq;f.color.source_max_pq=m.source_max_pq;
    for(int i=0;i<9;++i){
        f.color.ycc_to_rgb_matrix[i]={m.opponent_to_rgb_q13[i],8192};
        f.color.rgb_to_lms_matrix[i]={m.rgb_to_lms_q14[i],16384};
        if(i<3)f.color.ycc_to_rgb_offset[i]={1,i?2:16};
    }
    f.levels[0].level=1;
    auto prepare=[&](int i){
        f.levels[0].l1={50,2999,uint16_t(1200+i)};
        assert(pleazyng_dv_claim() && !pleazyng_dv_claim());
        auto token=pleazyng_dv_finish(&f.md,yuv,3840,2160,i);
        assert(token && !pleazyng_dv_claim());
        return token;
    };
    auto mode=pleazyng_videoout_link().active;
    assert(!armWire({},mode) && !armWire(live,{}));
    assert(armWire(live,mode));
    wireDeadline=WireClock::now();
    assert(!pleazyng_dv_claim() && wireReport().state==WireState::Expired);
    assert(armWire(live,mode));
    prepare(1);
    wireDeadline=WireClock::now();
    pleazyng_dv_sequence_flip(0,2,2,nullptr,nullptr,nullptr);
    assert(!wirePixels && wireReport().state==WireState::Expired);
    for(int fault:{1,2,3,4,5,6,7,8}){
        assert(armWire(live,mode));
        auto token=prepare(0);
        assert(wireReport().state==WireState::Ready);
        if(fault==8)cancelWire();
        wire_analyzer(token,fault==6?1:0,fault==7?nullptr:edid.data(),fault,nullptr);
        assert(wireReport().state==(fault==5?WireState::Changed:fault==8?WireState::Cancelled:WireState::Refused));
        assert(!wirePixels);
    }
    {
        assert(armWire(live,mode));
        auto token=prepare(17);
        std::vector<uint32_t> captured(3840*2160);
        wire_analyzer(token,17,edid.data(),0,captured.data());
        auto w=wireReport();
        assert(w.state==WireState::Retired && w.token==token && w.marker>UINT32_MAX);
        assert(!wirePixels && !pleazyng_dv_observed() && !pleazyng_dv_claim());
        auto ref=probeReference(live);
        assert(ref && ref->pts==17 && ref->rgbCrc==rgbCrc(captured.data(),captured.size()));
        auto *probe=cJSON_CreateObject(),*packets=cJSON_CreateArray();
        cJSON_AddItemToObject(probe,"dvLiveInfoFrames",packets);
        appendSignal(packets,HdmiFrames{97});
        auto dv=pleazyng_dv_status();
        cJSON_AddNumberToObject(probe,"schema",1);
        cJSON_AddNumberToObject(probe,"dvEdidLiveRead",PLZ_EDID_READ);
        cJSON_AddNumberToObject(probe,"dvEdidLive",int(live.status));
        cJSON_AddNumberToObject(probe,"dvCarrierState",dv.state);
        cJSON_AddNumberToObject(probe,"dvTiledVerified",pleazyng_dv_tiled());
        cJSON_AddNumberToObject(probe,"dvCompatibilityFlip",pleazyng_dv_observed());
        cJSON_AddNumberToObject(probe,"dvCarrierWidth",dv.width);
        cJSON_AddNumberToObject(probe,"dvCarrierHeight",dv.height);
        cJSON_AddNumberToObject(probe,"dvCarrierPackets",dv.packets);
        cJSON_AddNumberToObject(probe,"dvProbeVic",dv.probeVic);
        cJSON_AddNumberToObject(probe,"dvReferenceVic",ref->vic);
        cJSON_AddNumberToObject(probe,"dvReferenceRgbCrc32",ref->rgbCrc);
        cJSON_AddStringToObject(probe,"dvReferencePts","17");
        writeLink(probe,pleazyng_videoout_link(),0,ref->vic,w);
        auto *json=cJSON_PrintUnformatted(probe);
        assert(json);
        std::ofstream("analyzer.json")<<json;
        std::free(json);
        cJSON_Delete(probe);
        std::vector<char> rgb(captured.size()*3);
        for(size_t i=0;i<rgb.size();i++)rgb[i]=char(captured[i/3]>>(16-8*(i%3)));
        std::ofstream("analyzer.rgb",std::ios::binary).write(rgb.data(),rgb.size());
        // A repeated presentation of the same source must draw normally.
        wire_compatibility(token,17,edid.data(),0);
        assert(!pleazyng_dv_observed() && pleazyng_videoout_link().probe.marker==w.marker);
    }
    for(int fault:{1,2,3}){
        startSequence(live,0,97);
        auto token=prepare(0);
        wire_compatibility(token,0,fault==3?nullptr:edid.data(),fault);
        auto result=sequenceReport();
        assert(!result.count && result.state==(fault==1?SequenceState::Discontinuity:SequenceState::DisplayChanged));
    }
    startSequence({},0,0);
    assert(pleazyng_dv_claim());
    stopSequence();
    assert(!pleazyng_dv_finish(&f.md,yuv,3840,2160,0));
    assert(sequenceReport().state==SequenceState::Cancelled && !pleazyng_dv_claim());
    startSequence({},0,0);
    auto stale=prepare(0);
    for(int i=0;i<120;++i)pleazyng_dv_sequence_flip(0,i,1,nullptr,nullptr,nullptr);
    assert(sequenceReport().state==SequenceState::MissedFlip);
    startSequence({},0,0);
    auto next=prepare(0);
    wire_compatibility(stale,0,nullptr,0);
    assert(!sequenceReport().count);
    wire_compatibility(next,0,nullptr,0);
    assert(sequenceReport().count==1 && sequenceReport().virtualSink && !sequenceReport().stableTiming);
    pleazyng_dv_revoke(next);
    assert(sequenceReport().state==SequenceState::Discontinuity);
    startSequence({},0,0);
    auto paused=prepare(0);
    wire_compatibility(paused,0,nullptr,0);
    auto original=pleazyng_videoout_link().probe.marker;
    prepare(1);
    for(int i=0;i<120;++i)wire_compatibility(paused,0,nullptr,0);
    assert(sequenceReport().state==SequenceState::MissedFlip && sequenceReport().count==1);
    assert(pleazyng_videoout_link().probe.marker==original);
    startSequence(live,0,97);
    for(int i=0;i<24;++i){
        auto token=prepare(i);
        wire_compatibility(token,i,edid.data(),0);
        auto result=sequenceReport();
        assert(result.count==unsigned(i+1) && result.stableTiming==result.count && !result.virtualSink);
        assert(result.samples[i].metadataId==unsigned(i%16) && result.samples[i].pts==i);
        assert(result.samples[i].marker>UINT32_MAX && !pleazyng_dv_observed());
    }
    assert(sequenceReport().state==SequenceState::Complete && !pleazyng_dv_claim());
    auto *root=cJSON_CreateObject();
    writeSequence(root,sequenceReport());
    auto *json=cJSON_PrintUnformatted(root);
    assert(json);
    std::ofstream("sequence.json")<<json;
    std::free(json);
    cJSON_Delete(root);
    // A live analyzer run requires both the original display and a
    // successful packed copy for each retired marker. A compatibility
    // flip alone must never be reported as a carrier.
    assert(!armAnalyzerSequence({},mode) && !armAnalyzerSequence(live,{}));
    assert(armAnalyzerSequence(live,mode));
    sequence->deadline=WireClock::now();
    assert(!pleazyng_dv_claim() && sequenceReport().state==SequenceState::Expired);
    assert(armAnalyzerSequence(live,mode));
    auto skipped=prepare(0);
    pleazyng_dv_sequence_flip(skipped,0,1,&mode,&mode,nullptr);
    assert(sequenceReport().state==SequenceState::MissedFlip);
    for(int fault:{1,2,3,4,5,6,7,8,9}){
        assert(armAnalyzerSequence(live,mode));
        assert(!armWire(live,mode));
        auto token=prepare(0);
        if(fault==8)stopSequence();
        if(fault==9)sequence->deadline=WireClock::now();
        wire_analyzer(token,fault==6?1:0,fault==7?nullptr:edid.data(),fault,nullptr);
        auto r=sequenceReport();
        assert(!r.count && !sequence && !pendingSample && !analyzerArmed);
        assert(r.state==(fault==1?SequenceState::Discontinuity:fault==8?SequenceState::Cancelled:
                         fault==9?SequenceState::Expired:SequenceState::DisplayChanged));
    }
    assert(armAnalyzerSequence(live,mode));
    std::vector<uint32_t> capture(3840*2160);
    std::vector<char> bytes(capture.size()*3);
    std::ofstream burst("burst.rgb",std::ios::binary);
    for(int i=0;i<24;i++){
        auto token=prepare(i);
        wire_analyzer(token,i,edid.data(),0,capture.data());
        auto r=sequenceReport();
        assert(r.analyzer && !r.virtualSink && r.count==unsigned(i+1) && r.stableTiming==r.count);
        assert(!pleazyng_dv_observed() && r.samples[i].rasterCrc==rgbCrc(capture.data(),capture.size()));
        for(size_t j=0;j<bytes.size();j++)bytes[j]=char(capture[j/3]>>(16-8*(j%3)));
        assert(burst.write(bytes.data(),bytes.size()));
    }
    burst.close();
    assert(sequenceReport().state==SequenceState::Complete && !pleazyng_dv_claim());
    assert(!sequence && !analyzerArmed);
    root=cJSON_CreateObject();
    cJSON_AddNumberToObject(root,"schema",1);
    writeSequence(root,sequenceReport());
    json=cJSON_PrintUnformatted(root);
    assert(json);
    std::ofstream("burst.json")<<json;
    std::free(json);
    cJSON_Delete(root);
    const auto expected=sequenceReport();
    auto queue=[&](int i,int64_t pts=INT64_MIN){
        f.levels[0].l1={50,2999,uint16_t(1200+i)};
        assert(pleazyng_dv_claim() && !pleazyng_dv_claim());
        auto token=pleazyng_dv_finish(&f.md,yuv,3840,2160,pts==INT64_MIN?i:pts);
        assert(token);
        return token;
    };
    // A scope-limited display owner drives the real deferred swap path.
    // State changes are observable only after the exact VideoOut marker.
    struct Owner final : DisplayOwner {
        bool leased=false,hidden=false,connected=true,badStart=false,badEnd=false;
        bool badShow=false,restored=false;
        unsigned starts=0,stops=0,shows=0;
        Converter chip=Converter::Flava3;
        Converter claimMuted(const Sink& sink,unsigned vic)override{
            assert(!leased && sink.allows(vic) && vic==97);
            if(chip!=Converter::Unknown)leased=hidden=true;
            return chip;
        }
        bool current()override{return leased && connected;}
        bool mute(bool on)override{
            assert(leased && hidden!=on);
            hidden=on;
            if(!on)++shows;
            return on || !badShow;
        }
        size_t exchange(const HdmiCommand& msg,uint8_t *out,size_t size)override{
            assert(current() && hidden && size>=14 && msg.bytes()[1]==0x10 && msg.bytes()[12]==1);
            bool on=msg.bytes()[15]==9;
            if(on)++starts;else ++stops;
            out[1]=16;out[3]=64;out[8]=14;
            out[13]=on?badStart:badEnd;
            return 14;
        }
        void release(bool ok)override{
            assert(leased && (hidden || !connected));
            restored=ok;
            leased=false;
        }
    } owner;
    for(int fault=0;fault<5;++fault){
        Owner retry;
        OnboardOutput tx(retry);
        retry.badStart=fault==0;
        retry.badShow=fault==1;
        assert(tx.prepare(live,97)==!retry.badStart);
        if(fault==1)assert(!tx.retire());
        if(fault==2){
            Sink different=live;
            different.edid.back()^=1;
            assert(!tx.prepare(different,97));
        }
        if(fault==3)assert(!tx.prepare(live,93));
        if(fault==4){
            retry.connected=false;
            assert(!tx.retire());
            retry.connected=true;
        }
        retry.badStart=retry.badShow=false;
        assert(!tx.prepare(live,97) && !tx.retire() && !tx.retire());
        assert(retry.shows==unsigned(fault==1) && retry.starts==1 && retry.leased);
        assert(tx.stop() && retry.restored && retry.stops==1);
        assert(tx.prepare(live,97) && tx.retire() && tx.stop());
        assert(retry.restored && retry.stops==2);
    }
    assert(!armOnboard({},mode,owner) && armOnboard(live,mode,owner));
    assert(!owner.leased && !armBridge(live,mode));
    for(int i=0;i<3;i++){
        wire_analyzer(queue(i),i,edid.data(),0,capture.data());
        auto r=bridgeReport();
        assert(r.onboard && r.signalAccepted && r.shown==unsigned(i+1));
        assert(owner.starts==1 && owner.shows==1 && owner.leased && !owner.hidden);
        assert(expected.samples[i].rasterCrc==rgbCrc(capture.data(),capture.size()));
    }
    stopBridge();
    assert(owner.restored && !owner.leased && owner.stops==1);
    for(int fault=0;fault<8;fault++){
        owner=Owner{};
        owner.badStart=fault==0 || fault==5;
        owner.badEnd=fault==5;
        owner.badShow=fault==2;
        if(fault==3)owner.chip=Converter::Verde;
        if(fault==4)owner.chip=Converter::Unknown;
        assert(armOnboard(live,mode,owner));
        // 8 leaves the ordinary framebuffer intact on a rejected transaction.
        wire_analyzer(queue(0),0,edid.data(),fault==1?1:fault==6?5:fault==2||fault==7?0:8,nullptr);
        if(fault==7){
            owner.connected=false;
            wire_analyzer(queue(1),1,edid.data(),8,nullptr);
        }
        auto r=bridgeReport();
        assert(!r.active() && !owner.leased && r.shown==unsigned(fault==7));
        assert((r.state==BridgeState::Recovery)==(fault==5 || fault==7));
        assert(owner.starts==(fault==3 || fault==4?0u:1u));
        assert(owner.stops==(fault==3 || fault==4 || fault==7?0u:1u));
    }
    // Same EDID, changed mode during initial read, between packet setup
    // and the first flip, or during the final read before unmute.
    for(int fault:{11,12,13}){
        owner=Owner{};
        assert(armOnboard(live,mode,owner));
        wire_analyzer(queue(0),0,edid.data(),fault,nullptr);
        const auto r=bridgeReport();
        assert(r.state==BridgeState::Changed && !r.signalAccepted && !r.shown);
        assert(!owner.leased && !owner.shows && owner.starts==unsigned(fault!=11));
        assert(owner.stops==owner.starts && owner.restored==(fault!=11));
    }
    puts("Onboard HDMI owner: deferred reveal, one VSIF per session, partial writes, lost flips and hotplug passed");
    assert(!armTransmitter(live,mode) && !bridgeReport().active());
    // Run the production MMIO specialization with a passive RAM peripheral.
    // Only a reply to mute + configure + reveal may authorize signalAccepted.
    for(unsigned failAt=0;failAt<=5;++failAt){
        fixture::IccFixture host;
        if(failAt){
            host.fault=fixture::IccFixture::Fault::Remote;
            host.failedAt=failAt;
        }
        assert(host.publish(live));
        icc::Hardware controller(host);
        assert(armOnboard(live,mode,controller));
        wire_analyzer(queue(0),0,edid.data(),failAt==1 || failAt==2?8:0,nullptr);
        auto run=bridgeReport();
        const bool revealed=!failAt || failAt>3;
        assert(run.signalAccepted==revealed && run.shown==unsigned(revealed));
        if(revealed){
            wire_analyzer(queue(1),1,edid.data(),0,capture.data());
            assert(rgbCrc(capture.data(),capture.size())==expected.samples[1].rasterCrc);
            assert(host.sent==3);
        }
        stopBridge();
        assert(!bridgeReport().active() && host.handbacks==1);
        if(!failAt)assert(host.sent==5 && host.acks==5 && host.clean);
        if(failAt>3)assert(bridgeReport().state==BridgeState::Recovery);
    }
    {
        // A generation that is revoked between arming and the first
        // selected frame must produce no write to either mapped resource.
#ifdef __linux__
        static fixture::Loopback host;
        icc::Link link{1,Converter::Flava3,97,8,true,true,true,true};
        assert(icc::install(host.port) && !icc::install(host.port));
        assert(!armTransmitter(live,mode));
        assert(host.port.publish(link,live) && !pleazyng_dv_auto_start(3840,2160));
        assert(armTransmitter(live,mode));
        host.port.invalidate(link.generation);
        // A receiver can reconnect with identical EDID and timing. The
        // previously armed session must not claim the new generation.
        link.generation=2;
        assert(host.port.publish(link,live,&mode));
        wire_analyzer(queue(0),0,edid.data(),8,nullptr);
        auto r=bridgeReport();
        assert(!r.active() && !r.signalAccepted && !r.shown && r.controller.error==icc::Failure::Lease);
        assert(!r.controller.sent);
        wire_compatibility(0,0,edid.data(),0);
        auto altered=mode;
        altered.mode.encoding++;
        assert(!armTransmitter(live,altered) && !startBars(live,altered,BarRoute::Onboard));
        assert(!pleazyng_dv_auto_start(1920,1080) && !pleazyng_dv_auto_start(3840,2159));
        assert(pleazyng_dv_auto_start(3840,2160) && bridgeReport().automatic);
        auto offer=bridgeReport();
        assert(offer.generation && offer.offerEdidBytes==live.edid.size());
        assert(!offer.firstAcceptedMarker && !offer.firstReplies);
        uint64_t firstMarker=0;
        auto pid=host.start();
        for(int i=0;i<2;i++){
            wire_analyzer(queue(i),i,edid.data(),0,capture.data());
            auto shown=bridgeReport();
            assert(shown.onboard && shown.signalAccepted && !shown.rehearsal && shown.controller.sent==3);
            assert(!pleazyng_dv_allow_modeset());
            if(!i)firstMarker=shown.marker;
            assert(firstMarker && shown.firstAcceptedMarker==firstMarker && shown.firstReplies==3);
            assert(shown.directFrames==unsigned(i) && shown.shown==unsigned(i+1));
            assert(rgbCrc(capture.data(),capture.size())==expected.samples[i].rasterCrc);
        }
        stopBridge();
        host.expectHandback(pid,bridgeReport().controller);
        auto stopped=bridgeReport();
        assert(stopped.firstAcceptedMarker==firstMarker && stopped.firstReplies==3);
        assert(stopped.controller.replies==5 && stopped.generation==offer.generation);
        wire_compatibility(0,0,edid.data(),0);
        wire_compatibility(0,0,edid.data(),0);
        puts("Two-process ICC loopback passed registered display, five correlated replies and both 4K paths");
#endif
    }
    {
        const auto raw=fixture::legacy();
        const auto older=parseEdid(raw.data(),raw.size());
        assert(!armDirect(older,mode) && !armBridge(older,mode) && !armWire(older,mode));
        f.md.num_ext_blocks=2;
        f.levels[1].level=254;
        f.levels[1].l254.dm_version_index=2;
        assert(armRehearsal(older,mode,true));
        wire_analyzer(queue(0),0,raw.data(),9,nullptr);
        const auto dm2=bridge->presented.payload;
        assert(dm2.size()>=82);
        auto r=bridgeReport();
        assert(r.rehearsal && r.legacy && r.dmVersion==2 && !r.signalAccepted && r.shown==1 && r.modelRevealed);
        stopBridge();
        assert(bridgeReport().modelRestored && bridgeReport().controller.replies==5);
        wire_compatibility(0,0,edid.data(),0);
        assert(armRehearsal(live,mode,true));
        wire_analyzer(queue(0),0,edid.data(),9,nullptr);
        const auto& dm4=bridge->presented.payload;
        assert(dm4.size()==dm2.size()+7 && dm4[70]==dm2[70]+1);
        assert(dm4[dm2.size()+4]==254 && dm4.back()==2);
        stopBridge();
        wire_compatibility(0,0,edid.data(),0);
        f.md.num_ext_blocks=1;
    }
    assert(armRehearsal(live,mode));
    for(int i=0;i<4;i++){
        // Rehearsal must preserve the ordinary backbuffer at every flip.
        wire_analyzer(queue(i),i,edid.data(),9,nullptr);
        auto r=bridgeReport();
        assert(r.rehearsal && !r.onboard && !r.signalAccepted && r.modelEnabled && r.modelRevealed);
        assert(!r.modelRestored && r.shown==unsigned(i+1) && r.sourceUs==unsigned(i));
        assert(r.controller.sent==3 && r.controller.replies==3 && r.controller.polled==1);
    }
    stopBridge();
    assert(bridgeReport().modelRestored && bridgeReport().controller.sent==5 &&
           bridgeReport().controller.replies==5 && bridgeReport().controller.error==icc::Failure::None);
    // Registration can race the initial decoder pack. Prime before
    // presentation and compare the *embedded* picture to the golden CRC.
    assert(armDirect(live,mode));
    auto firstToken=queue(0);
    pleazyng_dv_prepare_surfaces();
    pleazyng_dv_prepare_surfaces();
    assert(bridgeReport().directOffered && !bridgeReport().shown && !surfaces.pending);
    wire_analyzer(firstToken,0,edid.data(),0,capture.data());
    assert(bridgeReport().directFrames==1 && surfaces.front);
    assert(expected.samples[0].rasterCrc==rgbCrc(capture.data(),capture.size()));
    stopBridge();
    wire_compatibility(0,0,edid.data(),0);
    wire_compatibility(0,0,edid.data(),0);
    // Revocation during the unlocked copy must release both references
    // without submitting a scanout or reviving the previous session.
    assert(armDirect(live,mode));
    queue(0);
    wire_register_only();
    pleazyng_dv_prime_surface([](uint32_t*,const uint32_t*,size_t bytes){
        assert(bytes==plz_tiled_words(3840,2160)*sizeof(uint32_t));
        stopBridge();
    });
    assert(!bridgeReport().active() && !surfaces.front && !surfaces.pending);
    wire_compatibility(0,0,edid.data(),0);
    puts("Initial direct picture matched reference and survived revocation during preroll");
    for(int deny=0;deny<=4;deny++){
        wire_deny(deny);
        assert(armDirect(live,mode));
        for(int i=0;i<5;i++){
            wire_analyzer(queue(i),i,edid.data(),0,capture.data());
            auto r=bridgeReport();
            assert(r.active() && r.directOffered && r.shown==unsigned(i+1));
            const bool fallback=deny>0 && deny<4;
            assert(r.directRc==(fallback?-100-deny:0));
            assert(r.surfaces==(fallback?0u:deny==4?unsigned(PLZ_DV_BASE_SURFACES):unsigned(PLZ_DV_SURFACES)));
            assert(r.directFrames==(fallback?0u:unsigned(i)));
            assert(expected.samples[i].rasterCrc==rgbCrc(capture.data(),capture.size()));
        }
        if(!deny){
            auto front=surfaces.front.get();
            assert(front);
            wire_analyzer(0,INT64_MIN,edid.data(),0,capture.data());
            assert(surfaces.front.get()==front && !surfaces.pending && bridgeReport().held==1);
            // The display still owns the last good frame after rejection.
            wire_analyzer(queue(5),5,edid.data(),1,nullptr);
            assert(!bridgeReport().active() && surfaces.front.get()==front && !surfaces.pending);
        }
        stopBridge();
        wire_compatibility(0,0,edid.data(),0);
        assert(!surfaces.front && !surfaces.pending);
        wire_compatibility(0,0,edid.data(),0);
    }
    wire_deny(0);
    assert(armDirect(live,mode));
    wire_analyzer(queue(0),0,edid.data(),0,nullptr);
    wire_analyzer(queue(1),1,edid.data(),10,nullptr);
    assert(surfaces.pending && !surfaces.front && !bridgeReport().active());
    wire_late();
    assert(!surfaces.pending && surfaces.front);
    // Rearm without a single intervening UI frame. Reuse the registered
    // set while keeping the late front out of the decoder's free slots.
    assert(armDirect(live,mode));
    wire_analyzer(queue(0),0,edid.data(),0,nullptr);
    assert(!surfaces.front && bridgeReport().directOffered);
    wire_analyzer(queue(1),1,edid.data(),0,nullptr);
    assert(surfaces.front && bridgeReport().directFrames==1);
    stopBridge();
    wire_compatibility(0,0,edid.data(),0);
    wire_compatibility(0,0,edid.data(),0);
    assert(!surfaces.pending && !surfaces.front);
    puts("Onboard rehearsal kept normal video. Direct scanout matched reference CRCs and survived late flips, rejection and allocation failures");
    // Independent zlib vectors for ID 1, length 3, payload 01 02 03.
    const StandardDvPacketState vector{{1,2,3},1};
    assert(metadataCrc32(0,vector)==0xc2d684e7u);
    assert(metadataCrc32(0xc2d684e7u,vector)==0x1ce51de4u);
    assert(!armBridge({},mode) && !armBridge(live,{}));
    assert(armBridge(live,mode));
    assert(!startBars(live,mode) && !armWire(live,mode) && !armAnalyzerSequence(live,mode));
    for(int i=0;i<24;i++){
        wire_analyzer(queue(i),i,edid.data(),0,capture.data());
        auto r=bridgeReport();
        assert(r.active() && r.shown==unsigned(i+1) && r.pts==i && r.metadataChanges==unsigned(i));
        assert(expected.samples[i].rasterCrc==rgbCrc(capture.data(),capture.size()));
        assert(!pleazyng_dv_observed());
    }
    auto sequenceCrc=bridgeReport().metadataCrc;
    assert(sequenceCrc);
    assert(std::ofstream("retired.crc")<<sequenceCrc);
    wire_analyzer(0,INT64_MIN,edid.data(),0,capture.data());
    assert(bridgeReport().metadataCrc==sequenceCrc);
    assert(bridgeReport().held==1 && expected.samples[23].rasterCrc==rgbCrc(capture.data(),capture.size()));
    queue(24);
    queue(25);
    auto chosen=queue(26),omitted=queue(27);
    assert(bridgeReport().skipped==1 && bridgeReport().metadataCrc==sequenceCrc);
    wire_analyzer(chosen,26,edid.data(),0,capture.data());
    assert(bridgeReport().metadataCrc!=sequenceCrc);
    auto check=rgbCrc(capture.data(),capture.size());
    wire_analyzer(omitted,27,edid.data(),0,capture.data());
    assert(check==rgbCrc(capture.data(),capture.size()));
    assert(bridgeReport().held==2 && bridgeReport().skipped==3 && bridgeReport().shown==25);
    assert(bridgeReport().felShown==25);
    // A redraw can retain the skipped PTS after consuming the selection
    // token. Decoding the next picture must not change the displayed one.
    const auto held=bridgeReport();
    auto resumed=queue(28);
    wire_analyzer(0,27,edid.data(),0,capture.data());
    assert(bridgeReport().active() && bridgeReport().held==3);
    assert(bridgeReport().shown==held.shown && bridgeReport().pts==held.pts);
    assert(bridgeReport().metadataCrc==held.metadataCrc && bridgeReport().felShown==held.felShown);
    assert(rgbCrc(capture.data(),capture.size())==check);
    wire_analyzer(resumed,28,edid.data(),0,nullptr);
    assert(bridgeReport().shown==26 && bridgeReport().pts==28 && bridgeReport().felShown==26);
    wire_compatibility(0,0,edid.data(),0);
    assert(bridgeReport().state==BridgeState::Stopped);
    // At 60 fps all fifteen selections through 250 ms remain valid even
    // when the decoder runs another quarter second ahead of the renderer.
    assert(armBridge(live,mode));
    queue(0);queue(1);
    auto anchor=queue(2);
    auto burstPts=[](int i){return 2+i*1000000/60;};
    uint64_t burstTokens[31]{};
    for(int i=1;i<=30;++i)burstTokens[i]=queue(i+2,burstPts(i));
    wire_analyzer(anchor,2,edid.data(),0,nullptr);
    const auto baseline=bridgeReport();
    assert(baseline.skipped==32 && baseline.shown==1 && baseline.felShown==1);
    for(int i=1;i<=15;++i){
        wire_analyzer(burstTokens[i],burstPts(i),edid.data(),0,nullptr);
        const auto r=bridgeReport();
        assert(r.active() && r.held==unsigned(i) && r.pts==2 && r.skipped==32);
        assert(r.shown==1 && r.felShown==1 && r.metadataCrc==baseline.metadataCrc);
    }
    wire_analyzer(burstTokens[16],burstPts(16),edid.data(),6,nullptr);
    assert(bridgeReport().state==BridgeState::Missed);
    // Redraw is allowed only after the matching token selected the omitted
    // PTS. A skipped frame never becomes a new origin for the 250 ms limit.
    for(int fault=0;fault<5;++fault){
        assert(armBridge(live,mode));
        queue(0);queue(1);
        auto shown=queue(2),early=queue(3,125002),last=queue(4,250002),late=queue(5,250003);
        wire_analyzer(shown,2,edid.data(),0,nullptr);
        if(fault==0)wire_analyzer(0,125002,edid.data(),6,nullptr);
        else{
            wire_analyzer(early,125002,edid.data(),0,nullptr);
            wire_analyzer(last,250002,edid.data(),0,nullptr);
            wire_analyzer(0,250002,edid.data(),0,nullptr);
            assert(bridgeReport().held==3 && bridgeReport().shown==1 && bridgeReport().pts==2);
            if(fault==1)wire_analyzer(early,125002,edid.data(),6,nullptr);
            if(fault==2)wire_analyzer(early,250002,edid.data(),6,nullptr);
            if(fault==3)wire_analyzer(late,250003,edid.data(),6,nullptr);
            if(fault==4){
                wire_analyzer(queue(6,300002),300002,edid.data(),0,nullptr);
                wire_analyzer(0,250002,edid.data(),6,nullptr);
            }
        }
        assert(bridgeReport().state==BridgeState::Missed);
    }
    for(int fault=1;fault<=7;++fault){
        assert(armBridge(live,mode));
        auto token=queue(0);
        wire_analyzer(token,fault==6?1:0,fault==7?nullptr:edid.data(),fault,nullptr);
        assert(!pleazyng_dv_bridge_active() && !bridgeReport().shown);
    }
    assert(armBridge(live,mode));
    wire_analyzer(queue(0),0,edid.data(),0,nullptr);
    wire_analyzer(queue(1),2,edid.data(),6,nullptr);
    assert(bridgeReport().state==BridgeState::Missed);
    assert(armBridge(live,mode));
    pleazyng_dv_revoke(queue(0));
    assert(!bridgeReport().active() && armBridge(live,mode));
    bridge->deadline=WireClock::now();
    assert(!pleazyng_dv_claim() && bridgeReport().state==BridgeState::Expired);
    assert(armBridge(live,mode) && pleazyng_dv_claim());
    stopBridge();
    assert(!pleazyng_dv_finish(&f.md,yuv,3840,2160,0) && !pleazyng_dv_bridge_active());
    // The full bridge test above exercises the fallback without a pool.
    // Run bands in reverse order against a crop that begins on an odd row.
    auto reverse=[](void*,plz_dv_slice slice,void *job,int count){
        assert(count==17);
        for(int n=count;n--;)slice(job,n,count);
    };
    // Odd chroma phase, even placement crossing tile rows, full UHD.
    for(int cropped:{1606,1604,2160}){
        f.levels[0].l1={50,2999,1200};
        assert(armBridge(live,mode) && pleazyng_dv_claim());
        auto ticket=pleazyng_dv_finish_sliced(&f.md,yuv,3840,cropped,1,0,reverse,nullptr);
        assert(ticket);
        wire_analyzer(ticket,1,edid.data(),0,capture.data());
        StandardDvMetadata meta;
        assert(authored(&f.md,meta,0));
        Transport linear;
        assert(linear.prepare(meta,yuv,3840*cropped*3/2,3840,cropped,1)==PLZ_DV_PACKED);
        auto picture=linear.scanout(live,97);
        assert(picture);
        for(size_t n=0;n<capture.size();n++)
            assert(capture[n]==(picture->raster.get()[n]|0xff000000u));
        stopBridge();
        assert(armDirect(live,mode));
        wire_compatibility(0,0,edid.data(),0); // register during menu display
        assert(bridgeReport().directOffered && pleazyng_dv_claim());
        ticket=pleazyng_dv_finish_sliced(&f.md,yuv,3840,cropped,1,0,reverse,nullptr);
        assert(ticket);
        wire_analyzer(ticket,1,edid.data(),0,capture.data());
        assert(bridgeReport().directFrames==1);
        for(size_t n=0;n<capture.size();n++)
            assert(capture[n]==(picture->raster.get()[n]|0xff000000u));
        assert(pleazyng_dv_claim());
        std::vector<uint16_t> bad(3840*cropped*3/2);
        bad.back()=4096; // final Cr sample, including the adjacent-row read
        assert(!pleazyng_dv_finish_sliced(&f.md,bad.data(),3840,cropped,2,0,reverse,nullptr));
        assert(bridgeReport().state==BridgeState::Unsupported);
        wire_compatibility(0,0,edid.data(),0);
        wire_compatibility(0,0,edid.data(),0);
    }
    puts("Continuous RGB output matches the analyzer, including rollover, redraws, drops and shutdown");
    for(unsigned v:{16,31,32,33,34,93,94,95,96,97}){
        VendorImages image{HdmiFrames{uint8_t(v)}};
        assert(image.valid(v));
        for(auto *bytes:{&image.gsp3,&image.gsp6})for(auto &b:*bytes){
            b^=1;assert(!image.valid(v));b^=1;
        }
        image.verde[0]^=1;assert(!image.valid(v));image.verde[0]^=1;
        image.flava3[3]^=1;assert(!image.valid(v));
    }
    puts("24 sampled 4K frames, metadata ID rollover, EDID, simulated vendor paths and cancellation passed");
}

extern "C" void wire_bars(const uint8_t*,int,uint32_t*,int);
static void check_bars(std::vector<uint32_t>& captured){
    auto edid=fixture::standard();
    auto live=parseEdid(edid.data(),edid.size());
    auto mode=pleazyng_videoout_link().active;
    assert(!startBars({},mode) && !startBars(live,{}));
    auto hdr=mode;hdr.dynamicRange=2;
    assert(!startBars(live,hdr));
    assert(startBars(live,mode) && !startBars(live,mode));
    assert(!armWire(live,mode));
    startSequence(live,0,97);
    assert(!sequenceReport().active());
    for(int i=0;i<3;i++){
        wire_bars(edid.data(),0,captured.data(),1);
        auto r=barReport();
        assert(r.retired==unsigned(i+1) && r.state==BarState::Running && r.vic==97);
        assert(rgbCrc(captured.data(),captured.size())==r.crc[i>0]);
        if(i<2){
            std::vector<char> rgb(captured.size()*3);
            for(size_t j=0;j<rgb.size();j++)rgb[j]=char(captured[j/3]>>(16-8*(j%3)));
            std::ofstream(i?"bars-steady.rgb":"bars-first.rgb",std::ios::binary).write(rgb.data(),rgb.size());
        }
    }
    bars->deadline=WireClock::now();
    wire_bars(edid.data(),0,nullptr,0);
    assert(!pleazyng_dv_bars_active() && barReport().state==BarState::Ended && barReport().retired==3);
    for(int fault=1;fault<=5;fault++){
        assert(startBars(live,mode));
        wire_bars(fault==5?nullptr:edid.data(),fault,nullptr,fault<=3);
        assert(!pleazyng_dv_bars_active() && barReport().state==BarState::Interrupted && !barReport().retired);
    }
    assert(startBars(live,mode));
    cancelBars();
    wire_bars(edid.data(),0,nullptr,0);
    assert(!bars && barReport().state==BarState::Cancelled);
    puts("4K bars: matching first and steady flips, timeout, cancellation, refusal, player entry, unplug and HDR passed");
}
static void controller_bars(){
    const auto mode=pleazyng_videoout_link().active;
    const auto edid=fixture::standard();
    const auto tv=parseEdid(edid.data(),edid.size());
    assert(!startBars(tv,mode,BarRoute::Onboard) && !pleazyng_dv_bars_active());
    for(auto raw:{edid,fixture::legacy()}){
        auto screen=parseEdid(raw.data(),raw.size());
        assert(startBars(screen,mode,BarRoute::Rehearsal));
        assert(!bars->model->enabled && !bars->model->revealed);
        for(int i=1;i<=3;i++){
            wire_bars(raw.data(),0,nullptr,2);
            assert(bars->model->enabled && bars->model->revealed);
            auto r=barReport();
            assert(r.route==BarRoute::Rehearsal && r.retired==unsigned(i) && r.controller.replies==3);
        }
        bars->deadline=WireClock::now();
        wire_bars(raw.data(),0,nullptr,0);
        auto r=barReport();
        assert(r.state==BarState::Ended && r.revealed && r.restored && r.legacy==screen.legacy());
        assert(r.controller.sent==5 && r.controller.replies==5);
    }
    for(int fault=1;fault<=8;fault++){
        assert(startBars(tv,mode,BarRoute::Rehearsal));
        wire_bars(fault==5?nullptr:edid.data(),fault,nullptr,(fault<=3 || fault==8)?2:0);
        auto r=barReport();
        assert(!r.retired && !r.revealed && !bars && r.state==BarState::Interrupted);
        assert(r.controller.sent==((fault<=3 || fault>=7)?3u:0u));
    }
    assert(startBars(tv,mode,BarRoute::Rehearsal));
    wire_bars(edid.data(),0,nullptr,2);
    pleazyng_dv_close_videoout();
    assert(!bars && barReport().state==BarState::Cancelled && barReport().restored);
#ifdef __linux__
    static fixture::Loopback host;
    assert(icc::install(host.port));
    icc::Link link{1,Converter::Flava3,97,8,true,true,true,true};
    assert(host.port.publish(link,tv,&mode) && startBars(tv,mode,BarRoute::Onboard));
    host.port.invalidate(1);
    link.generation=2;
    assert(host.port.publish(link,tv,&mode));
    wire_bars(edid.data(),0,nullptr,0);
    assert(!bars && barReport().state==BarState::Refused && !barReport().controller.sent);
    assert(startBars(tv,mode,BarRoute::Onboard));
    auto pid=host.start();
    std::vector<uint32_t> rgb(3840*2160);
    for(int i=0;i<3;i++){
        wire_bars(edid.data(),0,rgb.data(),1);
        auto r=barReport();
        assert(r.route==BarRoute::Onboard && r.revealed && !r.restored && r.controller.sent==3);
        assert(rgbCrc(rgb.data(),rgb.size())==r.crc[i>0]);
    }
    bars->deadline=WireClock::now();
    wire_bars(edid.data(),0,nullptr,0);
    auto r=barReport();
    host.expectHandback(pid,r.controller);
    assert(r.state==BarState::Ended && r.retired==3 && r.restored && !bars);
    puts("Onboard test bars passed real renderer and two-process ICC simulation");
#endif
}
int main(){
    wire_open();
    if(std::getenv("PS5_TEST_CONTROLLER_BARS")){
        controller_bars();
        wire_close();
        return 0;
    }
    auto report=pleazyng_videoout_link();
    check_report(report);
    unsigned vic=plz_output_vic(&report.active);
    auto edid=fixture::standard();
    auto sink=parseEdid(edid.data(),edid.size());
    constexpr int w=3840,h=2160;
    constexpr size_t pixels=w*h,words=pixels*3/2;
    std::shared_ptr<uint16_t> yuv(new uint16_t[words],std::default_delete<uint16_t[]>());
    std::vector<uint32_t> readback(pixels);
    for(size_t i=0;i<words;i++)yuv.get()[i]=(i*47+i/659+23)%4096;
    StandardDvMetadata m;
    m.opponent_to_rgb_q13={9574,0,13802,9574,-1540,-5348,9574,17610,0};
    m.rgb_to_lms_q14={7222,8771,390,2654,12430,1300,0,422,15962};
    m.source_min_pq=16;m.source_max_pq=3079;m.source_diagonal=42;
    m.level1={50,2999,1200};
    m.level2={{3079,2010,2012,2120,2000,2022,UINT16_MAX},{2099,2030,2020,2080,2040,1980,5}};
    Stream stream;
    auto id=stream.epoch();
    std::ofstream trace("virtual.jsonl"),prefixes("virtual.rgb",std::ios::binary);
    std::array<char,15360*3> prefix{};
    std::optional<Scanout> frame;
    for(int tick=0;tick<60;tick++){
        const int index=tick*2/5;
        if(!frame || frame->pts!=index){
            m.level1[2]=1200+index/3;
            yuv.get()[pixels-1]=index;
            auto acquire=[&]{
                assert(stream.enqueue(id,m,yuv,words,w,h,index));
                frame=stream.acquire(id,index,sink,vic);
                assert(frame && frame->infoframes.intact() && frame->infoframes.avi[7]==vic);
            };
            acquire();
            auto send=[&](unsigned timing,bool reject){
                return wire_flip(frame->raster.get(),readback.data(),index,timing,reject);
            };
            if(index==6){
                assert(!send(93,false)); // same dimensions, wrong refresh
                assert(!send(vic,true)); // rejected flip must not advance metadata
                assert(stream.complete(frame->ticket,false));
                acquire();
            }
            assert(send(vic,false));
            for(size_t i=0;i<pixels;i++)
                assert(readback[i]==(frame->raster.get()[i]|0xff000000u));
            for(size_t i=0;i<prefix.size();i++)
                prefix[i]=char(readback[i/3]>>(16-8*(i%3)));
            assert(stream.complete(frame->ticket,true));
        }
        prefixes.write(prefix.data(),prefix.size());
        trace<<"{\"ns\":"<<tick*1001000000LL/60<<",\"picture\":"<<index
             <<",\"width\":3840,\"height\":2160,\"bits\":8,\"drm\":null,\"aviTerc4\":";
        packet(trace,frame->aviIsland,true);
        trace<<",\"vsifTerc4\":";
        packet(trace,frame->vendorIsland,false);
        if(!tick){
            auto crc=rgbCrc(readback.data(),pixels);
            auto *probe=cJSON_CreateObject(),*packets=cJSON_CreateArray();
            cJSON_AddItemToObject(probe,"dvLiveInfoFrames",packets);
            appendSignal(packets,frame->infoframes);
            cJSON_AddNumberToObject(probe,"simulated",1);
            cJSON_AddNumberToObject(probe,"dvEdidLiveRead",2);
            cJSON_AddNumberToObject(probe,"dvEdidLive",int(sink.status));
            cJSON_AddNumberToObject(probe,"dvCarrierState",PLZ_DV_PACKED);
            cJSON_AddNumberToObject(probe,"dvTiledVerified",1);
            cJSON_AddNumberToObject(probe,"dvCarrierWidth",w);
            cJSON_AddNumberToObject(probe,"dvCarrierHeight",h);
            cJSON_AddNumberToObject(probe,"dvCarrierPackets",frame->packets);
            cJSON_AddNumberToObject(probe,"dvReferenceVic",vic);
            cJSON_AddNumberToObject(probe,"dvReferenceRgbCrc32",rgbCrc(frame->raster.get(),pixels));
            cJSON_AddStringToObject(probe,"dvReferencePts","0");
            auto link=pleazyng_videoout_link();
            link.probe=wire_sample();
            writeLink(probe,link,link.probe.token,vic);
            auto *json=cJSON_PrintUnformatted(probe);
            assert(json);
            std::ofstream("virtual-probe.json")<<json;
            std::free(json);
            cJSON_Delete(probe);
            trace<<",\"reference\":true,\"pts\":0,\"rgbCrc32\":"<<crc;
        }
        trace<<"}\n";
    }
    prefixes.close();trace.close();
    assert(prefixes && trace);
    assert(pleazyng_flip_stats().retired==24);
    sequence_test(m,yuv.get());
    check_bars(readback);
    wire_close();
    std::cout<<"Virtual HDMI: all 24 UHD rasters matched through both tiled VideoOut buffers\n";
}

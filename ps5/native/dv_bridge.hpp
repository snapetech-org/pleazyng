// SPDX-License-Identifier: GPL-3.0-or-later
// Included inside plzdv in dv_output.hpp. Both output paths share the
// exact same flip-selected carriers. Only the onboard path owns signalling.
// Guarded by probeLock. A surface can be leased again only after the
// decoder, selected picture, pending flip and displayed front all let go.
struct DirectSurfaces {
    uint8_t *base=nullptr;
    unsigned count=0;
    std::array<std::weak_ptr<uint32_t>,PLZ_DV_SURFACES> users{};
    std::shared_ptr<uint32_t> pending,front;
    std::shared_ptr<uint32_t> take(){
        if(base)for(size_t i=0;i<count;i++)if(users[i].expired()){
            auto ptr=reinterpret_cast<uint32_t*>(base+i*PLZ_DV_STRIDE);
            std::shared_ptr<uint32_t> slot(ptr,[](uint32_t*){});
            users[i]=slot;
            return slot;
        }
        return {};
    }
};
static DirectSurfaces surfaces;
struct BridgeSession {
    struct Slot {
        Transport::Picture picture;
        uint64_t token=0;
        bool reconstructed=false;
    };
    std::optional<FlavaRehearsal> model;
    std::optional<RehearsalController> simulator;
    std::optional<icc::Hardware> hardware;
    std::optional<OnboardOutput> output;
    icc::Report transactions()const{
        if(simulator)return simulator->stats;
        if(hardware)return hardware->stats;
        return {};
    }
    WireClock::time_point firstFlip{};
    int64_t firstPts=0;
    Sink sink;
    plz_output_sample mode{};
    const plz_tile_row *map=nullptr;
    WireClock::time_point deadline;
    std::shared_ptr<Transport::Recycle> cache;
    std::array<Slot,PLZ_DV_READY> slots{};
    unsigned capacity=PLZ_DV_BASE_READY;
    Slot current{};
    // Fifteen frames at 60 Hz, plus one entry for timestamp rounding.
    static constexpr uint64_t holdUs=250000;
    std::array<std::pair<uint64_t,int64_t>,16> omitted{};
    // The renderer may redraw a selected omission after consuming its
    // token. Remember only that selection, independently of decoder churn.
    std::pair<uint64_t,int64_t> heldSelection{};
    unsigned count=0,omit=0;
    int64_t lastDecoded=INT64_MIN,lastPacked=INT64_MIN;
    uint64_t newest=0,pending=0;
    bool cut=false,held=false;
    StandardDvPacketState presented;
    std::optional<StandardDvPacketBatch> next;

    bool link(const plz_output_sample *sample,int (*readEdid)(uint8_t*))const{
        return sample && plz_same_timing(&mode,sample) && bridgeEligible(sink,*sample,output.has_value()) &&
               tileMap.load()==map && wireSinkLocked(readEdid,sink);
    }
    static int convert(BridgeSession& session,Slot& slot,StandardDvMetadata metadata,
                       const uint16_t *src,int w,int h,int64_t pts,plz_dv_dispatch dispatch,void *owner,
                       std::shared_ptr<uint32_t> target){
        // Filter at serialization, before computing the transmitted ID,
        // packet count and CRC. Keep validation of the full authored input.
        metadata.allow_cm4=session.sink.acceptsCm4();
        return Transport::convert<true>(slot.picture,session.cache,std::move(metadata),src,
                                       size_t(w)*h*3/2,w,h,pts,session.map,dispatch,owner,std::move(target));
    }
    void pop(){
        --count;
        for(unsigned i=0;i<count;++i)slots[i]=std::move(slots[i+1]);
        slots[count]={};
    }
    // Only the renderer knows which decoded picture survived frame selection.
    // Embed metadata after that selection, directly in the tiled prefix. The
    // alpha byte is always ff and therefore contributes even parity.
    bool embed(bool refresh){
        auto& p=current.picture;
        next=PrepareStandardDvPackets(p.metadata,presented,refresh,p.width,p.height);
        if(!next)return false;
        for(size_t n=0;n<next->count;++n){
            const auto& block=next->packets[n];
            for(size_t j=0;j<StandardDvPacketBatch::kPixelsPerPacket;++j){
                const size_t bit=j%(block.size()*8);
                const unsigned data=(block[bit/8]>>(7-bit%8))&1u;
                const size_t pos=n*StandardDvPacketBatch::kPixelsPerPacket+j;
                const size_t x=pos%3840,y=pos/3840;
                auto& pixel=p.pixels.get()[65536*(x/512)+map[y][x%512]];
                pixel^=(data^__builtin_parity(pixel))<<4;
            }
        }
#ifdef __SSE2__
        if(p.direct){
            // Only metadata was written through the cache. Flush each
            // four-pixel tile run in the prefix before handing off to HDMI.
            const size_t words=next->count*StandardDvPacketBatch::kPixelsPerPacket;
            uintptr_t previous=0;
            for(size_t pos=0;pos<words;pos+=4){
                size_t x=pos%3840;
                auto addr=uintptr_t(p.pixels.get()+65536*(x/512)+map[pos/3840][x%512])&~uintptr_t(63);
                if(addr!=previous)_mm_clflush(reinterpret_cast<const void*>(addr));
                previous=addr;
            }
            _mm_mfence();
        }
#endif
        return true;
    }
};
static BridgeReport bridgeStats;
static std::shared_ptr<BridgeSession> bridge,claimedBridge;
static std::atomic<bool> bridgeActive{false};
static void endBridgeLocked(BridgeState state){
    if(!bridge)return;
    bridgeActive.store(false);
    if(bridge->output && !bridge->output->stop())state=BridgeState::Recovery;
    if(bridge->model)bridgeStats.modelRestored=bridge->model->restored;
    bridgeStats.controller=bridge->transactions();
    bridgeStats.state=state;
    bridge.reset();
    if(report.load()!=PLZ_DV_PROCESSING)report.store(PLZ_DV_IDLE);
}
static void expireBridgeLocked(){
    if(bridge && !bridgeStats.shown && WireClock::now()>=bridge->deadline)
        endBridgeLocked(BridgeState::Expired);
}
BridgeReport bridgeReport(){
    std::lock_guard<std::mutex> guard(probeLock);
    expireBridgeLocked();
    if(bridge)bridgeStats.controller=bridge->transactions();
    return bridgeStats;
}
void stopBridge(){
    std::lock_guard<std::mutex> guard(probeLock);
    endBridgeLocked(BridgeState::Stopped);
}
static bool startBridge(const Sink& sink,const plz_output_sample& mode,DisplayOwner *owner,bool rehearsal=false,bool direct=false,
                        icc::Platform *driver=nullptr,uint64_t generation=0,bool automatic=false){
    std::lock_guard<std::mutex> guard(probeLock);
    expireBridgeLocked();
    updateWireLocked();
    auto map=tileMap.load();
    auto vic=plz_output_vic(&mode);
    if(bridge || !map || sequence || barsRunning.load() || wire.waiting() ||
       wire.state==WireState::Submitted || report.load()==PLZ_DV_ARMED || report.load()==PLZ_DV_PROCESSING ||
       !videoOutUhd(vic) || !bridgeEligible(sink,mode,rehearsal || owner || driver))return false;
    for(unsigned y=0;y<128;++y)for(unsigned x=0;x<512;x+=4)
        for(int i=1;i<4;++i)if(map[y][x+i]!=map[y][x]+i)return false;
#ifndef __SSE2__
    if(direct)return false;
#endif
    if(direct)for(unsigned y=0;y<128;++y)for(unsigned x=0;x<512;x+=4)
        if((map[y&~3u][x]&15) || map[y][x]!=map[y&~3u][x]+4*(y&3))return false;
    try{
        auto test=std::make_shared<BridgeSession>();
        test->sink=sink;
        if(rehearsal)test->output.emplace(test->simulator.emplace(test->model.emplace()));
        else if(driver)test->output.emplace(test->hardware.emplace(*driver,generation));
        else if(owner)test->output.emplace(*owner);
        test->map=map;
        test->mode=mode;
        test->deadline=WireClock::now()+std::chrono::seconds(60);
        bridge=std::move(test);
    }catch(const std::bad_alloc&){return false;}
    bridgeStats={};
    bridgeStats.generation=generation;
    bridgeStats.automatic=automatic;
    if(automatic)bridgeStats.offerEdidBytes=unsigned(sink.edid.size());
    bridgeStats.legacy=sink.legacy();
    bridgeStats.dmVersion=sink.dmVersion;
    bridgeStats.directRequested=direct;
    bridgeStats.rehearsal=rehearsal;
    bridgeStats.onboard=owner || driver;
    bridgeStats.state=BridgeState::Armed;
    bridgeStats.vic=vic;
    clearWireLocked(WireState::Idle);
    if(measurements.analyzer)measurements={};
    reference.reset();
    awaitingFlip=observed=0;
    tiled.store(0);
    bridgeActive.store(true);
    report.store(PLZ_DV_ARMED);
    return true;
}
bool armBridge(const Sink& sink,const plz_output_sample& mode){
    return startBridge(sink,mode,nullptr);
}
bool armDirect(const Sink& sink,const plz_output_sample& mode){
    return startBridge(sink,mode,nullptr,false,true);
}
bool armRehearsal(const Sink& sink,const plz_output_sample& mode,bool direct){
    return startBridge(sink,mode,nullptr,true,direct);
}
bool armTransmitter(const Sink& sink,const plz_output_sample& mode){
    auto *driver=icc::platform.load();
    const auto generation=driver?driver->available(sink,mode):0;
    return generation && startBridge(sink,mode,nullptr,false,true,driver,generation);
}
bool armOnboard(const Sink& sink,const plz_output_sample& mode,DisplayOwner& owner){
    return startBridge(sink,mode,&owner);
}
static uint64_t prepareBridge(const std::shared_ptr<BridgeSession>& run,const void *raw,
                              const uint16_t *src,int w,int h,int64_t pts,int profile,
                              plz_dv_dispatch dispatch,void *owner){
    // claim serializes producers. Do the full raster pass outside probeLock
    // so a renderer can retire the previous picture while decoding the next.
    bool full=false;
    std::shared_ptr<uint32_t> target;
    BridgeSession::Slot slot;
    int result=PLZ_DV_INVALID_FRAME;
    try{
        {
            std::lock_guard<std::mutex> guard(probeLock);
            if(run!=bridge){report.store(PLZ_DV_IDLE);return 0;}
            full=run->count>=run->capacity;
            if(!full && bridgeStats.directRequested && bridgeStats.directOffered && !bridgeStats.directRc)
                target=surfaces.take();
        }
        StandardDvMetadata m;
        if(src && raw && w==3840 && h>=2 && h<=2160 && !(h&1) && pts!=INT64_MIN &&
           authored(static_cast<const AVDOVIMetadata*>(raw),m,profile)){
            if(full){
                slot.picture.metadata.scene_refresh=m.scene_refresh;
                result=PLZ_DV_PACKED;
            }else result=BridgeSession::convert(*run,slot,std::move(m),src,w,h,pts,dispatch,owner,std::move(target));
        }
    }catch(const std::bad_alloc&){result=PLZ_DV_NO_MEMORY;}
    std::lock_guard<std::mutex> guard(probeLock);
    expireBridgeLocked();
    if(run!=bridge){report.store(PLZ_DV_IDLE);return 0;}
    auto& s=*run;
    const unsigned kind=profile?unsigned(profile):7u;
    if(result!=PLZ_DV_PACKED || (bridgeStats.profile && bridgeStats.profile!=kind) || pts<=s.lastDecoded){
        report.store(PLZ_DV_IDLE);
        endBridgeLocked(result==PLZ_DV_NO_MEMORY?BridgeState::NoMemory:BridgeState::Unsupported);
        return 0;
    }
    if(!++probeSerial)++probeSerial;
    s.newest=probeSerial;
    s.lastDecoded=pts;
    bridgeStats.profile=kind;
    if(full){
        // The newest packed picture is the latest possible hold origin,
        // even if the renderer drained the queue while we parsed metadata.
        // Ineligible lookahead must not evict selectable omissions.
        if(uint64_t(pts)-uint64_t(s.lastPacked)<=BridgeSession::holdUs)
            s.omitted[s.omit++%s.omitted.size()]={s.newest,pts};
        // Never replace an older picture that the player is about to show.
        s.cut|=slot.picture.metadata.scene_refresh;
        ++bridgeStats.skipped;
    }else{
        s.lastPacked=pts;
        slot.token=s.newest;
        // The decoder uses zero only for a composed FEL picture. Explicit
        // profile 7 carries a single-layer picture through the same queue.
        slot.reconstructed=profile==0;
        slot.picture.metadata.scene_refresh|=s.cut;
        s.cut=false;
        s.slots[s.count++]=std::move(slot);
        ++bridgeStats.queued;
    }
    report.store(PLZ_DV_ARMED);
    return s.newest;
}
} // namespace plzdv
extern "C" int pleazyng_dv_auto_ready(){
    auto *driver=plzdv::icc::platform.load();
    return driver && plzdv::tileMap.load() && driver->autoReady();
}
extern "C" int pleazyng_dv_auto_start(int w,int h){
    using namespace plzdv;
    auto *driver=icc::platform.load();
    if(!driver || w!=3840 || h<2 || h>2160 || (h&1))return 0;
    try{
        Sink tv;
        plz_output_sample mode{};
        const auto generation=driver->candidate(tv,mode);
        return generation && startBridge(tv,mode,nullptr,false,true,driver,generation,true);
    }catch(const std::bad_alloc&){return 0;}
}
extern "C" int pleazyng_dv_direct_requested(){
    using namespace plzdv;
    std::lock_guard<std::mutex> guard(probeLock);
    if(!bridge || !bridgeStats.directRequested)return PLZ_DV_DIRECT_OFF;
    return bridgeStats.directOffered?PLZ_DV_DIRECT_ATTEMPTED:PLZ_DV_DIRECT_NEW;
}
extern "C" void pleazyng_dv_direct_offer(void *base,int rc,unsigned count){
    using namespace plzdv;
    std::lock_guard<std::mutex> guard(probeLock);
    if(!rc && (!base || (count!=PLZ_DV_SURFACES && count!=PLZ_DV_BASE_SURFACES)))rc=-5;
    surfaces.base=rc?nullptr:static_cast<uint8_t*>(base);
    surfaces.count=rc?0:count;
    if(bridge && bridgeStats.directRequested){
        bridgeStats.directOffered=true;
        bridgeStats.directRc=rc;
        bridgeStats.surfaces=surfaces.count;
        if(!rc)bridge->capacity=count-1;
    }
}
// The decoder may have packed the first picture before the render thread
// registered its buffers. Move it during preroll, before the timed flip.
// Only the render thread selects/embeds a picture or unregisters surfaces.
// A seek from the decoder may revoke the session during the transfer.
extern "C" void pleazyng_dv_prime_surface(plz_prime_copy transfer){
    using namespace plzdv;
    std::shared_ptr<BridgeSession> run;
    std::shared_ptr<uint32_t> src,dst;
    uint64_t token;
    size_t bytes;
    try{
        std::lock_guard<std::mutex> guard(probeLock);
        if(!transfer || !bridge || !bridge->count || bridge->current.token ||
           !bridgeStats.directRequested || !bridgeStats.directOffered || bridgeStats.directRc)return;
        const auto& first=bridge->slots[0];
        const auto& p=first.picture;
        if(p.direct || !p.pixels || p.width!=3840 || p.height!=2160)return;
        bytes=plz_tiled_words(p.width,p.height)*sizeof(uint32_t);
        if(!bytes || bytes>PLZ_DV_STRIDE || !(dst=surfaces.take()))return;
        src=p.pixels;
        token=first.token;
        run=bridge;
    }catch(const std::bad_alloc&){return;}
    transfer(dst.get(),src.get(),bytes);
    std::lock_guard<std::mutex> guard(probeLock);
    if(run!=bridge || !run->count || run->current.token || run->slots[0].token!=token)return;
    auto& p=run->slots[0].picture;
    if(p.pixels!=src)return;
    p.pixels=std::move(dst);
    p.direct=true;
}
extern "C" int pleazyng_dv_direct_idle(){
    using namespace plzdv;
    std::lock_guard<std::mutex> guard(probeLock);
    surfaces.base=nullptr;
    for(auto& slot:surfaces.users)if(!slot.expired())return 0;
    return 1;
}
extern "C" void pleazyng_dv_direct_flip(int retired){
    using namespace plzdv;
    std::lock_guard<std::mutex> guard(probeLock);
    if(retired==1)surfaces.front=std::move(surfaces.pending);
    else surfaces.pending.reset();
    if(retired<0){
        surfaces.base=nullptr;
        surfaces.front.reset();
        endBridgeLocked(BridgeState::Stopped);
    }
}
extern "C" int pleazyng_dv_bridge_active(){return plzdv::bridgeActive.load();}
extern "C" int pleazyng_dv_bridge_room(){
    using namespace plzdv;
    std::lock_guard<std::mutex> guard(probeLock);
    return bridge && bridge->count<bridge->capacity;
}
extern "C" int pleazyng_dv_bridge_copy(uint64_t marker,uint64_t token,int64_t pts,
        const plz_output_sample *mode,int player,int w,int h,size_t bytes,
        int (*readEdid)(uint8_t*),void (*copy)(const uint32_t*,size_t)){
    using namespace plzdv;
    std::lock_guard<std::mutex> guard(probeLock);
    expireBridgeLocked();
    if(!bridge)return 0;
    auto& s=*bridge;
    if(!player){
        if(s.current.token)endBridgeLocked(BridgeState::Stopped);
        return 0;
    }
    if(!s.current.token && !token)return 0;
    if(!copy || w!=3840 || h!=2160 || bytes!=plz_tiled_words(w,h)*sizeof(uint32_t) || !s.link(mode,readEdid)){
        endBridgeLocked(BridgeState::Changed);
        return 0;
    }
    if(!token && pts==INT64_MIN && s.current.token)pts=bridgeStats.pts;
    if(!marker || marker<=bridgeStats.marker || s.pending || pts<bridgeStats.pts){
        endBridgeLocked(BridgeState::Missed);
        return 0;
    }
    bool cut=false;
    while(s.count && s.slots[0].picture.pts<pts){
        cut|=s.slots[0].picture.metadata.scene_refresh;
        ++bridgeStats.skipped;
        s.pop();
    }
    if(cut){
        if(s.count)s.slots[0].picture.metadata.scene_refresh=true;
        else s.cut=true;
    }
    if(token && s.count && s.slots[0].token==token && s.slots[0].picture.pts==pts){
        s.current=std::move(s.slots[0]);
        s.pop();
        try{
            if(!s.embed(false)){endBridgeLocked(BridgeState::Unsupported);return 0;}
        }catch(const std::bad_alloc&){endBridgeLocked(BridgeState::NoMemory);return 0;}
        s.held=false;
        s.heldSelection={};
    }else{
        const auto selected=std::make_pair(token,pts);
        const bool redraw=pts==bridgeStats.pts && (!token || token==s.current.token);
        const bool repeat=s.heldSelection.first && pts==s.heldSelection.second &&
                          (!token || selected==s.heldSelection);
        // The hold budget always starts at the last real picture. Repeated
        // omissions must never extend it or move the selection backwards.
        const bool advance=token>s.current.token && pts>bridgeStats.pts &&
            (!s.heldSelection.first || pts>s.heldSelection.second) &&
            uint64_t(pts)-uint64_t(bridgeStats.pts)<=BridgeSession::holdUs && (!s.count || token<s.slots[0].token) &&
            std::find(s.omitted.begin(),s.omitted.end(),selected)!=s.omitted.end();
        if(!s.current.token || !(redraw || repeat || advance)){
            endBridgeLocked(BridgeState::Missed);
            return 0;
        }
        if(advance)s.heldSelection=selected;
        s.held=true;
    }
    if(s.output && !s.output->prepare(s.sink,bridgeStats.vic)){
        endBridgeLocked(BridgeState::SignalFailed);
        return 0;
    }
    // A successful first mute and packet setup may take two driver
    // round trips. Recheck before exposing a packed surface to VideoOut.
    if(s.output && !bridgeStats.shown && !s.link(mode,readEdid)){
        endBridgeLocked(BridgeState::Changed);
        return 0;
    }
    // Require the usual fence, PTS, sink and timing in rehearsal mode.
    // Leave the GPU-rendered compatibility picture entirely untouched.
    if(s.model)bridgeStats.modelEnabled=s.model->enabled;
    else{
        if(s.current.picture.direct)surfaces.pending=s.current.picture.pixels;
        copy(s.current.picture.pixels.get(),bytes);
    }
    s.pending=marker;
    return 1;
}
extern "C" void pleazyng_dv_bridge_retire(uint64_t marker,const plz_output_sample *mode,int (*readEdid)(uint8_t*)){
    using namespace plzdv;
    std::lock_guard<std::mutex> guard(probeLock);
    if(!bridge)return;
    auto& s=*bridge;
    if(!marker || marker!=s.pending){endBridgeLocked(BridgeState::Missed);return;}
    if(!s.link(mode,readEdid)){endBridgeLocked(BridgeState::Changed);return;}
    if(s.output){
        if(!s.output->retire()){endBridgeLocked(BridgeState::SignalFailed);return;}
        if(s.model)bridgeStats.modelRevealed=s.model->revealed;
        else{
            if(bridgeStats.automatic && !bridgeStats.signalAccepted){
                bridgeStats.firstAcceptedMarker=marker;
                bridgeStats.firstReplies=s.transactions().replies;
            }
            bridgeStats.signalAccepted=true;
        }
    }
    s.pending=0;
    bridgeStats.marker=marker;
    if(s.held){++bridgeStats.held;return;}
    if(s.current.picture.direct)++bridgeStats.directFrames;
    if(bridgeStats.shown && s.next->next_state.metadata_id!=s.presented.metadata_id)
        ++bridgeStats.metadataChanges;
    s.presented=std::move(s.next->next_state);
    bridgeStats.metadataCrc=metadataCrc32(bridgeStats.metadataCrc,s.presented);
    s.next.reset();
    auto now=WireClock::now();
    if(bridgeStats.shown){
        auto elapsed=std::chrono::duration_cast<std::chrono::microseconds>(now-s.firstFlip).count();
        bridgeStats.recordTime(uint64_t(elapsed),uint64_t(s.current.picture.pts)-uint64_t(s.firstPts));
    }else{
        s.firstPts=s.current.picture.pts;
        s.firstFlip=now;
    }
    bridgeStats.pts=s.current.picture.pts;
    if(s.current.reconstructed)++bridgeStats.felShown;
    ++bridgeStats.shown;
    bridgeStats.state=BridgeState::Playing;
    if(s.model && bridgeStats.shown==2880)endBridgeLocked(BridgeState::Complete);
}
namespace plzdv {

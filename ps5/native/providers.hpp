// SPDX-License-Identifier: GPL-3.0-or-later
// A saved pane is an opaque stable provider ID. Resolve just before use and
// promote through the provider host so history and progress stay attached.
    std::map<string,string> paneTitles;
    std::map<string,double> paneStarts;
    double paneStart(const string& source)const{
        auto entry=paneStarts.find(source);
        if(entry!=paneStarts.end())return entry->second;
        return std::max(0.,double(recent_lookup(source.c_str())));
    }
    vector<string> resolved,agents;
    vector<PartAccess> partKeys;
    struct PendingPane { Hub* owner; unsigned version; size_t index; };
    static bool splitSource(const string& value,string& id,string& item){
        if(value.compare(0,6,"evo://"))return false;
        auto slash=value.find('/',6);
        if(slash==string::npos || slash==6 || slash+1==value.size())return false;
        id=value.substr(6,slash-6);item=value.substr(slash+1);
        return id.size()<EVO_PROVIDER_MAX_ID && item.size()<EVO_PROVIDER_MAX_ITEM_ID &&
               id.find_first_not_of("abcdefghijklmnopqrstuvwxyz0123456789_-")==string::npos &&
               item.find_first_of("\r\n")==string::npos;
    }
    bool pin(const string& source,const string& title,const TitlePtr& media={}){
        string id,item;
        if(!splitSource(source,id,item) || panes.size()>=4 ||
           std::find(panes.begin(),panes.end(),source)!=panes.end())return false;
        paneStarts.erase(source);
        if(media && (media->live || media->resume>0))paneStarts[source]=media->live?-1:media->resume;
        paneTitles[source]=title.empty()?pleazyng::origin(source.c_str()):title;
        restorePending=false;panes.push_back(source);return true;
    }
    string paneTitle(const string& ref)const{
        auto it=paneTitles.find(ref);
        return it==paneTitles.end()?pleazyng::origin(ref.c_str()):it->second;
    }
#include "workspace.hpp"
    void abandonResolution(){
        resolved.clear();agents.clear();partKeys.clear();busy=false;
    }
    void resolvePane(size_t index){
        if(index==panes.size()){
            const bool book=reading && toolsOpen;
            vector<double> starts;
            for(const auto& ref:panes)starts.push_back(paneStart(ref));
            if(!mosaic.open(resolved,agents,game.live() && game.alongside,partKeys,book,starts))page.hint="Closing previous streams. Try again shortly.";
            else if(book)closeTools();
            else if(!game.live() && restorePending && savedGrid.items==panes){
                mosaic.restore(savedGrid.focus,savedGrid.audio,savedGrid.pinned,savedGrid.muted,
                               savedGrid.mixed,savedGrid.gain,savedGrid.order);
            }
            restorePending=false;abandonResolution();return;
        }
        auto ref=panes[index];
        if(ref.compare(0,6,"evo://")){
            resolved.push_back(ref);agents.emplace_back();partKeys.emplace_back();resolvePane(index+1);return;
        }
        string id,item;
        auto* request=new PendingPane{this,generation,index};
        if(!splitSource(ref,id,item) || evo_provider_resolve_chain(id.c_str(),item.c_str(),
            [](int ok,const evo_stream_choice_t* choices,int count,void* arg){
                std::unique_ptr<PendingPane> req(static_cast<PendingPane*>(arg));
                auto& h=*req->owner;
                if(!h.visible || !h.busy || req->version!=h.generation || req->index!=h.resolved.size())return;
                // Prefer the highest resolution compatible direct rendition,
                // preserving provider order for ties. Only use a fallback if
                // there is no usable direct stream. Never forward bearer headers.
                if(ok && choices)for(int pass=0;pass<2;++pass){
                    int best=-1;
                    string selected,selectedAgent;
                    PartAccess key;
                    for(int i=0;i<count;++i){
                        auto& c=choices[i];
                        if(!!c.fallback!=pass || c.needs_resolver || c.width>4096 || c.height>2160 ||
                           c.width<0 || c.height<0 || !web(c.url) || c.width*c.height<=best)continue;
                        string agent=c.headers;
                        PartAccess access;
                        if(agent.compare(0,14,"X-Plex-Token: ")==0){
                            string provider,item;
                            if(!splitSource(h.panes[req->index],provider,item) ||
                               !access.bind(provider,c.url,agent,c.size_bytes,evo_net_http_get_sync))continue;
                            agent.clear();
                        }else if(!agent.empty()){
                            if(agent.compare(0,12,"User-Agent: "))continue;
                            agent.erase(0,12);
                            if(agent.size()>=2 && agent.substr(agent.size()-2)=="\r\n")agent.resize(agent.size()-2);
                            if(agent.find_first_of("\r\n")!=string::npos)continue;
                        }
                        best=c.width*c.height;selected=c.url;selectedAgent=std::move(agent);key=std::move(access);
                    }
                    if(best<0)continue;
                    h.resolved.push_back(std::move(selected));h.agents.push_back(std::move(selectedAgent));
                    h.partKeys.push_back(std::move(key));
                    h.resolvePane(req->index+1);return;
                }
                h.abandonResolution();
                h.page.hint="No compatible preview for pane "+std::to_string(req->index+1)+". Check server access or choose another source.";
            },request)!=0){
            delete request;abandonResolution();page.hint="Reconnect the media provider and try again.";
        }
    }
    void watch(){
        if(busy || panes.size()<2 || panes.size()>4)return;
        ++generation;abandonResolution();busy=true;resolvePane(0);
    }
    void promote(int index){
        if(index<0 || index>=int(panes.size()))return;
        auto ref=panes[index],title=paneTitle(ref);
        double start=mosaic.position(index);
        if(start<0)start=mosaic.ready(index)?0:std::max(0.,paneStart(ref));
        if(paneStart(ref)>=0)paneStarts.erase(ref);
        mosaic.close();
        if(!ref.compare(0,6,"evo://")){
            if(!ProviderHostScreen::launchRecent(ref.c_str(),title.c_str(),start))
                page.hint="This provider is unavailable.";
        }else play(ref,"Multiview "+std::to_string(index+1),start);
    }

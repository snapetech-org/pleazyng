// SPDX-License-Identifier: GPL-3.0-or-later
// Only stable library item IDs can be restored. A fresh resolve is required
// after selecting Start Multiview. Never serialize playable URLs or headers.
    struct Workspace {
        vector<string> items;
        int focus=0,audio=0,corner=0;
        bool floating=false,pinned=false,muted=false;
        Mosaic::Placement placement{};
        int mixed=-1;
        std::array<int,4> gain{100,100,100,100},order{0,1,2,3};
    } savedGrid;
    bool restorePending=false;
    static bool restorable(const string& source){
        string provider,item;
        if(!splitSource(source,provider,item) || item.size()>120)return false;
        if(provider=="plex" && (item.rfind("video:",0)==0 || item.rfind("track:",0)==0)){
            auto colon=item.find(':',6);
            if(colon==string::npos || colon<=6 || colon+1>=item.size() ||
               item.find_first_not_of("0123456789",colon+1)!=string::npos)return false;
            string server=item.substr(6,colon-6);
            if(server[0]=='@')return server.size()>1 && server.find_first_not_of(
                "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_.",1)==string::npos;
            return server.find_first_not_of("0123456789")==string::npos;
        }
        if(provider!="emby" && provider!="jellyfin")return false;
        auto pos=item.find(':');
        if(pos==string::npos || pos+1>=item.size())return false;
        string kind=item.substr(0,pos);
        return (kind=="tv" || kind=="i" || kind=="a") &&
            item.find_first_not_of("0123456789abcdefABCDEF-",pos+1)==string::npos;
    }
    void gridWrite(cJSON *root){
        if(savedGrid.items.empty())return;
        auto *ws=cJSON_CreateObject(),*items=cJSON_CreateArray();
        cJSON_AddItemToObject(root,"multiview",ws);
        cJSON_AddItemToObject(ws,"items",items);
        for(const auto &id:savedGrid.items)cJSON_AddItemToArray(items,cJSON_CreateString(id.c_str()));
        cJSON_AddNumberToObject(ws,"focus",savedGrid.focus);
        cJSON_AddNumberToObject(ws,"audio",savedGrid.audio);
        if(savedGrid.mixed>=0)cJSON_AddNumberToObject(ws,"mixed",savedGrid.mixed);
        auto *levels=cJSON_CreateArray(),*positions=cJSON_CreateArray();
        cJSON_AddItemToObject(ws,"gains",levels);
        cJSON_AddItemToObject(ws,"order",positions);
        for(size_t i=0;i<savedGrid.items.size();i++){
            cJSON_AddItemToArray(levels,cJSON_CreateNumber(savedGrid.gain[i]));
            cJSON_AddItemToArray(positions,cJSON_CreateNumber(savedGrid.order[i]));
        }
        cJSON_AddNumberToObject(ws,"corner",savedGrid.corner);
        cJSON_AddItemToObject(ws,"floating",cJSON_CreateBool(savedGrid.floating));
        cJSON_AddItemToObject(ws,"pinned",cJSON_CreateBool(savedGrid.pinned));
        cJSON_AddItemToObject(ws,"muted",cJSON_CreateBool(savedGrid.muted));
        if(savedGrid.placement.width>0){
            auto *box=cJSON_CreateObject();cJSON_AddItemToObject(ws,"placement",box);
            cJSON_AddNumberToObject(box,"left",savedGrid.placement.left);
            cJSON_AddNumberToObject(box,"top",savedGrid.placement.top);
            cJSON_AddNumberToObject(box,"width",savedGrid.placement.width);
        }
    }
    void gridRead(cJSON *root){
        Workspace ws;
        const auto items=prop(root,"items");
        if(!cJSON_IsArray(items))return;
        for(auto e=items->child;e;e=e->next){
            if(ws.items.size()>=4 || !cJSON_IsString(e) || !e->valuestring || !restorable(e->valuestring) ||
               std::find(ws.items.begin(),ws.items.end(),e->valuestring)!=ws.items.end())return;
            ws.items.push_back(e->valuestring);
        }
        if(ws.items.size()<2)return;
        auto number=[&](const char *key,int max){
            const auto n=prop(root,key);
            return cJSON_IsNumber(n)?std::clamp(n->valueint,0,max):0;
        };
        ws.focus=number("focus",int(ws.items.size())-1);
        ws.audio=number("audio",int(ws.items.size())-1);
        ws.corner=number("corner",3);
        ws.floating=cJSON_IsTrue(prop(root,"floating"));
        ws.pinned=cJSON_IsTrue(prop(root,"pinned"));
        ws.muted=cJSON_IsTrue(prop(root,"muted"));
        const int count=int(ws.items.size());
        if(auto second=prop(root,"mixed");ws.pinned && cJSON_IsNumber(second) &&
           second->valueint>=0 && second->valueint<count && second->valueint!=ws.audio)
            ws.mixed=second->valueint;
        auto levels=prop(root,"gains"),positions=prop(root,"order");
        for(int i=0;i<count;i++){
            if(auto n=cJSON_GetArrayItem(levels,i);cJSON_IsNumber(n))
                ws.gain[i]=std::clamp(n->valueint,0,100);
            if(auto n=cJSON_GetArrayItem(positions,i);cJSON_IsNumber(n))ws.order[i]=n->valueint;
        }
        for(int i=0;i<count;i++)if(std::count(ws.order.begin(),ws.order.begin()+count,i)!=1){
            ws.order={0,1,2,3};break;
        }
        if(auto *box=prop(root,"placement")){
            auto coordinate=[&](const char *key){
                auto n=prop(box,key);
                return cJSON_IsNumber(n) && n->valuedouble>=0 && n->valuedouble<=1?float(n->valuedouble):0.f;
            };
            ws.placement={coordinate("left"),coordinate("top"),coordinate("width")};
        }
        savedGrid=std::move(ws);
    }
    void captureGrid(){
        if(game.live() || panes.size()<2 || !std::all_of(panes.begin(),panes.end(),restorable)){
            page.hint="Save a mix of Plex, Jellyfin and Emby library items. Direct links stay temporary.";
            return;
        }
        const bool current=mosaic.active;
        savedGrid={panes,current?mosaic.focus:0,current?mosaic.audible:0,mosaic.corner,
                   mosaic.floating,current&&mosaic.locked,current&&mosaic.muted,mosaic.placement};
        if(current){
            savedGrid.gain=mosaic.gain;savedGrid.mixed=mosaic.mixed;savedGrid.order=mosaic.order;
        }
        restorePending=true;
        page.hint="Saved on this console. Open Multiview to restore these sources.";save();
    }
    void gridActions(){
        if(panes.size()>=2){
            add("Layout","Triangle also changes the layout during playback",mosaic.floating?"Floating":"Side by side",
                [this]{mosaic.cycle();restorePending=false;paneMenu(false);});
            add("Save layout","Keep the library item IDs on this console","",[this]{captureGrid();});
        }
        if(!savedGrid.items.empty()){
            add("Restore layout","Replace the current selection. Choose Start Multiview to reconnect.","",[this]{
                panes=savedGrid.items;paneTitles.clear();paneStarts.clear();restorePending=true;
                mosaic.floating=savedGrid.floating;mosaic.corner=savedGrid.corner;mosaic.placement=savedGrid.placement;
                paneMenu(false);
            });
            add("Forget saved layout","Clear saved items and layout on this console","",[this]{
                savedGrid={};restorePending=false;save();paneMenu(false);
            });
        }
    }
    bool editStack(uint32_t keys){
        using namespace PadButtons;
        if(!mosaic.floating || mosaic.fullscreen)return false;
        if(!keys)return mosaic.editing;
        if(keys&L3){mosaic.editing=!mosaic.editing;return true;}
        if(!mosaic.editing)return false;
        if(keys&(Cross|Circle)){mosaic.editing=false;return true;}
        mosaic.adjust(!!(keys&Right)-!!(keys&Left),!!(keys&Down)-!!(keys&Up),!!(keys&R1)-!!(keys&L1));
        return true;
    }
    string gridStatus(){
        if(mosaic.editing)return "D-pad  Move    L1 / R1  Resize    Cross  Done";

        string title=(mosaic.fullscreen?"Fullscreen  /  ":mosaic.floating?"Floating  /  ":"Multiview  /  ")+std::to_string(mosaic.focus+1);
        if(mosaic.focus<int(panes.size()))title+="  "+paneTitle(panes[mosaic.focus]).substr(0,32);
        title+="   "+std::to_string(mosaic.gain[mosaic.focus])+"%";
        title+=mosaic.muted?"   Muted":"   Audio "+std::to_string(mosaic.audible+1);
        if(!mosaic.muted && mosaic.mixed>=0)title+=" + "+std::to_string(mosaic.mixed+1);
        if(!mosaic.muted && mosaic.locked)title+=" pinned";
        if(mosaic.fullscreen)return title+"    Circle  Return";
        title+=mosaic.floating?"   L3  Move / resize":"   L3  Swap";
        title+="   L1  Mix   L2 / R2  Volume   Touchpad  Fullscreen";
        return title;
    }

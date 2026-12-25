// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. Keep the underlying shelf and any in-memory server session
// intact while the reading menu is open. Only opaque IDs and positions persist.
    struct Bookmark { string key; int part,line; bool large; };
    vector<Bookmark> bookmarks;
    Page shelfPage;
    bool toolsOpen=false,rtl=false,illustration=false;
    int zoom=0,scan=-1,hits=0;
    float panX=.5f,panY=0;
    string needle;
    std::map<int,string> figures;
    int firstRow=0,pastRow=0;
    int visibleLines()const{return large?15:20;}
    int lastLine()const{return std::max(firstRow,pastRow-visibleLines());}
    void readRow(int row){
        row=std::clamp(row,0,std::max(0,int(text.size())-1));
        auto next=figures.lower_bound(row);
        illustration=next!=figures.end() && next->first==row;
        picture.clear();zoom=0;panX=.5f;panY=0;
        if(illustration){
            firstRow=line=row;pastRow=row+1;
            drawPage(book.read(next->second,16u<<20));return;
        }
        firstRow=next==figures.begin()?0:std::prev(next)->first+1;
        pastRow=next==figures.end()?int(text.size()):next->first;
        line=std::min(row,lastLine());
    }

    void readMarks(cJSON *state){
        large=cJSON_IsTrue(prop(state,"largePrint"));
        rtl=cJSON_IsTrue(prop(state,"rightToLeft"));
        auto *list=prop(state,"bookmarks");
        for(auto *it=list?list->child:nullptr;it && bookmarks.size()<256;it=it->next){
            auto *a=prop(it,"part"),*b=prop(it,"line");
            auto key=str(it,"key");
            if(key.size()==16 && key.find_first_not_of("0123456789abcdef")==string::npos &&
               cJSON_IsNumber(a) && cJSON_IsNumber(b) && a->valueint>=0 && a->valueint<10000 &&
               b->valueint>=0 && b->valueint<=60000)
                bookmarks.push_back({key,a->valueint,b->valueint,!!cJSON_IsTrue(prop(it,"large"))});
        }
    }
    void writeMarks(cJSON *state){
        cJSON_AddItemToObject(state,"largePrint",cJSON_CreateBool(large));
        cJSON_AddItemToObject(state,"rightToLeft",cJSON_CreateBool(rtl));
        auto *list=cJSON_CreateArray();
        cJSON_AddItemToObject(state,"bookmarks",list);
        for(auto& m:bookmarks){
            auto *item=cJSON_CreateObject();
            cJSON_AddStringToObject(item,"key",m.key.c_str());
            cJSON_AddNumberToObject(item,"part",m.part);
            cJSON_AddNumberToObject(item,"line",m.line);
            cJSON_AddItemToObject(item,"large",cJSON_CreateBool(m.large));
            cJSON_AddItemToArray(list,item);
        }
    }
    int markIndex()const{
        auto key=keyFor(book.path);
        for(size_t i=0;i<bookmarks.size();++i){
            auto &m=bookmarks[i];
            if(m.key==key && m.part==part && m.line==line && (comic || m.large==large))return (int)i;
        }
        return -1;
    }
    void toggleMark(){
        int i=markIndex();
        if(i>=0)bookmarks.erase(bookmarks.begin()+i);
        else{
            if(bookmarks.size()>=256){openTools();page.hint="Remove a bookmark to save another.";return;}
            bookmarks.push_back({keyFor(book.path),part,line,large});
        }
        save();
        if(toolsOpen)openTools();
    }
    void closeTools(){
        if(!toolsOpen)return;
        toolsOpen=false;scan=-1;needle.clear();page=std::move(shelfPage);
    }
    string positionName(int index,int row)const{
        return comic?"Page "+std::to_string(index+1):
            "Chapter "+std::to_string(index+1)+"   /   Line "+std::to_string(row+1);
    }
    static string folded(string s){
        for(auto &c:s)if(c>='A' && c<='Z')c=char(c+32);
        return s;
    }
    void searchPage(){
        // One bounded chapter per update. Circle can stop a search at any time.
        if(!toolsOpen || scan<0 || needle.empty())return;
        int i=scan++;
        vector<string> other;
        if(i!=part && !oneOf(extension(parts[i]),"|png|jpg|jpeg|bmp|webp|")){
            std::map<int,string> unused;
            other=book.chapterRows(parts[i],book.read(parts[i]),large?72:95,unused);
        }
        auto &source=i==part?text:other;
        for(int row=0;row<(int)source.size() && hits<200;row++){
            if(folded(source[row]).find(needle)==string::npos)continue;
            add(source[row],positionName(i,row),"Read",[this,i,row]{
                closeTools();chapter(i,row);
            });
            ++hits;
        }
        if(scan==(int)parts.size() || hits>=200){
            page.hint=hits?std::to_string(hits)+" matching lines":"No matches";
            scan=-1;needle.clear();
        }else page.hint="Searching chapter "+std::to_string(scan+1);
    }
    void openTools(){
        if(!toolsOpen){shelfPage=std::move(page);toolsOpen=true;}
        scan=-1;needle.clear();
        page={"Reading",bookName,{},0};
        add("Resume",positionName(part,line),"",[this]{closeTools();});
        if(mosaic.reading){
            add("Stop Multiview","Keep this page open","",[this]{mosaic.close();closeTools();});
            add("Switch pane","L3 changes focus and audio while reading","",[this]{mosaic.move(1);closeTools();});
            if(panes.size()>1){
                add(mosaic.locked?"Follow focus":"Pin audio","Select the main sound source","",[this]{mosaic.lockAudio();closeTools();});
                add("Mix audio","Add or remove a second source","",[this]{mosaic.mix();closeTools();});
            }
            add("Change layout","Switch between a grid and a primary stream","",[this]{mosaic.cycle();closeTools();});
            add("Move video","Switch sides of the page","",[this]{bookLeft=!bookLeft;closeTools();});
        }else if(!panes.empty() && panes.size()<=3){
            add("Read with Multiview","Watch or listen beside this page",std::to_string(panes.size()),[this]{
                if(!busy){++generation;abandonResolution();busy=true;resolvePane(0);}
            });
        }else add("Read with Multiview","Select one to three sources in Multiview before opening a book","",[this]{
            page.hint="Close the book and choose up to three sources from Multiview.";
        });
        add(markIndex()<0?"Add bookmark":"Remove bookmark","Square while reading","",[this]{toggleMark();});
        add(comic?"Go to page":"Go to chapter","1 to "+std::to_string(parts.size()),"",[this]{
            prompt(comic?"Page number":"Chapter number",[this](string value){
                if(value.size()<=5 && value.find_first_not_of("0123456789")==string::npos){
                    long n=std::strtol(value.c_str(),nullptr,10);
                    if(n>0 && n<=(long)parts.size()){closeTools();chapter(int(n)-1);return;}
                }
                page.hint="Enter a number from 1 to "+std::to_string(parts.size());
            });
        });
        serverProgress();
        if(!comic)add("Find in book","Search text across chapters","",[this]{
            prompt("Find text",[this](string s){
                page={"Search results","Searching",{},0};
                add("Reading menu","Return to bookmarks","",[this]{openTools();});
                needle=folded(s);scan=hits=0;
            });
        });
        if(!figures.empty())add("Chapter illustrations","Open an image at its original resolution",
            std::to_string(figures.size()),[this]{figureList(0);});
        if(comic || illustration || !figures.empty())add("Page direction","Swap Left and Right for the illustrated chapter",
            rtl?"Right to left":"Left to right",[this]{rtl=!rtl;save();openTools();});
        auto key=keyFor(book.path);
        for(auto &m:bookmarks)if(m.key==key && m.part<(int)parts.size()){
            add(positionName(m.part,m.line),"Square on that page removes this bookmark","Bookmark",[this,m]{
                closeTools();if(!comic)large=m.large;chapter(m.part,m.line);
            });
        }
        if(!comic && parts.size()>1){
            // Window large spines around the current chapter. Direct jumps cover the rest.
            for(int i=std::max(0,part-200);i<std::min((int)parts.size(),part+201);++i)
                add("Chapter "+std::to_string(i+1),parts[i].substr(parts[i].rfind('/')+1),
                    part==i?"Current":"",[this,i]{closeTools();chapter(i);});
        }
    }
    void figureList(int start){
        page={"Illustrations",bookName,{},0};
        add("Reading menu","Return to bookmarks","",[this]{openTools();});
        if(start>0)add("Previous page","","",[this,start]{figureList(start-100);});
        int n=0;
        for(auto &entry:figures){
            if(n++<start)continue;
            if(n>start+100){
                add("Next page","","",[this,start]{figureList(start+100);});break;
            }
            int row=entry.first;
            add(text[row],positionName(part,row),line==row?"Current":"",[this,row]{closeTools();readRow(row);});
        }
    }
    bool bookLeft=false;
    bool bookPane(int& left)const{
        left=bookLeft;
        return visible && reading && !busy && !toolsOpen && mosaic.active && mosaic.reading;
    }
    void readerInput(uint32_t keys){
        using namespace PadButtons;
        if(mosaic.reading){
            if(keys&L2){mosaic.adjustGain(-10);return;}
            if(keys&R2){mosaic.adjustGain(10);return;}
            if(keys&L3){mosaic.move(1);return;}
            if(keys&R3){mosaic.mute();return;}
            if(keys&TouchPad){bookLeft=!bookLeft;return;}
        }
        if(keys&Options){openTools();return;}
        if(keys&Square){toggleMark();return;}
        if(keys&L1){if(part>0)chapter(part-1);return;}
        if(keys&R1){if(part+1<(int)parts.size())chapter(part+1);return;}
        bool image=comic || illustration;
        if(keys&Triangle){
            if(image){zoom=(zoom+1)%4;panX=.5f;panY=0;}
            else{
                int offset=line*(large?72:95);large=!large;chapter(part,offset/(large?72:95));
            }
            return;
        }
        if(image && zoom && (keys&(Left|Right|Up|Down))){
            panX=std::clamp(panX+((keys&Right)?.125f:(keys&Left)?-.125f:0.f),0.f,1.f);
            panY=std::clamp(panY+((keys&Down)?.125f:(keys&Up)?-.125f:0.f),0.f,1.f);
            return;
        }
        // A chapter with figures must not change direction on each transition
        // between a text page and an image.
        bool reverse=rtl && (image || !figures.empty());
        if(keys&(Down|Cross|(reverse?Left:Right))){
            if(line<lastLine())line=std::min(lastLine(),line+((keys&Down)?1:visibleLines()-1));
            else if(!comic && pastRow<int(text.size()))readRow(pastRow);
            else if(part+1<(int)parts.size())chapter(part+1);
        }else if(keys&(Up|(reverse?Right:Left))){
            if(line>firstRow)line=std::max(firstRow,line-((keys&Up)?1:visibleLines()-1));
            else if(!comic && firstRow>0)readRow(firstRow-1);
            else if(part>0)chapter(part-1,60000);
        }
    }
    void viewport(const void* pixels,float& x,float& y,float& w,float& h)const{
        if(!reading || !zoom || !(comic || illustration) || picture.empty() || pixels!=picture.data())return;
        // Use the original GPU texture. Clip at the display edge with no
        // cropped copy or second decode even for large magazine scans.
        const float magnification[]={1,1.5f,2,3};
        w*=magnification[zoom];h*=magnification[zoom];
        x=(1920.f-w)*(w>1920?panX:.5f);
        y=(1080.f-h)*(h>1080?panY:.5f);
    }

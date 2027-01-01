// SPDX-License-Identifier: GPL-3.0-or-later
// The Flutter external access directory routes a search to a provider.
// No account credentials or media URLs are included in these links.
    static string musicDestination(const plztv::MusicDestination& site,string query,string region){
        if(region.size()!=2 || region.find_first_not_of("ABCDEFGHIJKLMNOPQRSTUVWXYZ")!=string::npos)region="CA";
        for(char& c:region)c=char(c-'A'+'a');
        for(char& c:query)if(static_cast<unsigned char>(c)<32 || c==127)c=' ';
        auto begin=query.find_first_not_of(' ');
        if(begin==string::npos)query.clear();
        else query=query.substr(begin,query.find_last_not_of(' ')-begin+1);
        string id=site.id,host=site.host,path=site.path;
        if(id=="amazon-music"){
            if(region=="us")host="music.amazon.com";
            if(region=="gb")host="music.amazon.co.uk";
            if(region=="au")host="music.amazon.com.au";
            if(region=="de")host="music.amazon.de";
            if(region=="jp")host="music.amazon.co.jp";
        }
        if(id=="apple-music")path="/"+region+"/search";
        string base="https://"+host;
        if(query.empty())return base+(id=="apple-music"?"/"+region+"/":"/");
        return base+path+(*site.parameter?"?"+string(site.parameter)+"=":"/")+encode(query);
    }
    void musicSites(string query={},string region="CA",bool remember=true){
        show("Music services","Scan a code to open the provider on your phone.",remember);
        add("Search","Artist, album or track",query.empty()?"Browse":query,[this,region]{
            prompt("Artist, album or track",[this,region](string term){
                if(term.size()>300){page.hint="Use a shorter search.";return;}
                musicSites(term,region,false);
            });
        });
        add("Region","Apple Music and Amazon Music",region,[this,query]{
            prompt("Two-letter country code",[this,query](string code){
                for(char& c:code)if(c>='a' && c<='z')c=char(c-'a'+'A');
                if(code.size()!=2 || code.find_first_not_of("ABCDEFGHIJKLMNOPQRSTUVWXYZ")!=string::npos){
                    page.hint="Enter a two-letter country code.";return;
                }
                musicSites(query,code,false);page.pos=1;
            });
        });
        if(!query.empty())add("Clear search","","",[this,region]{musicSites({},region,false);});
        for(const auto& site:plztv::musicDestinations){
            string url=musicDestination(site,query,region);
            auto host=url.substr(8,url.find('/',8)-8);
            add(site.name,host,"QR",[this,url,host,name=string(site.name)]{
                auto qr=loginQr(url);
                if(!qr){page.hint="Use a shorter search to create a QR code.";return;}
                show(name,"Scan with your phone to open this service.");
                page.destination=std::move(qr);
                add("Back",host,"",[this]{back();});
            });
        }
    }

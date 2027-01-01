// SPDX-License-Identifier: GPL-3.0-or-later
// Run the actual download progress store, conflict review, request ordering
// and batch controls in a private working directory with a scripted server.
#include "cJSON.h"
#include "../../console/common/resume_ticks.h"
#include <algorithm>
#include <cassert>
#include <cstdlib>
#include <dirent.h>
#include <fstream>
#include <functional>
#include <map>
#include <memory>
#include <string>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>
using std::string;
using std::vector;
using Json=std::unique_ptr<cJSON,decltype(&cJSON_Delete)>;
static const char* evo_data_path(const char *name){return name;}
static cJSON* prop(cJSON* o,const char* key){return cJSON_GetObjectItemCaseSensitive(o,key);}
static string str(cJSON* o,const char* key){
    auto v=prop(o,key);
    return cJSON_IsString(v)?v->valuestring:"";
}
static string asJson(cJSON* o){
    char* data=cJSON_PrintUnformatted(o);assert(data);
    string raw(data);std::free(data);return raw;
}

struct Console {
    struct {string activeId()const{return "default";}} profileStore;
    struct Rule {string provider,id,title,identity;};
    string account=string(64,'a');
    string ruleIdentity(const Rule&)const{return account;}
    static string safeId(string value){return value;}
    static string plexScope(const string&){return {};}
    static bool decimalId(const string&){return false;}
    static string keyFor(string value){return value;}
    static string encode(string value){return value;}
    static string extension(const string& path){return path.substr(path.rfind('.')+1);}
    static bool audible(const string&){return false;}
    static bool videoFile(const string& ext){return ext=="mp4";}
    static string playbackClock(long long pos){return std::to_string(pos);}
    static bool albumAuth(string,string& host,string& auth,string& user){
        host="https://example.test";auth="auth";user="u";return true;
    }
    static bool writeSettingsBackupFile(string path,string data,size_t=16384){
        return bool(std::ofstream(path)<<data);
    }
    static bool readSettingsBackupFile(string path,string& data,size_t=16384){
        return bool(std::ifstream(path)>>data);
    }
    using Action=std::function<void()>;
    using Result=std::function<void(const string&)>;
    struct Page { string title,hint;std::map<string,Action> rows; } page;
    vector<Page> stack;
    string method,url,loading;
    Result accept;
    std::function<void(int)> reject;
    bool busy=false;
    void show(string name,string hint,bool remember=true){
        if(remember)stack.push_back(page);
        page={name,hint,{}};
    }
    void back(){assert(!stack.empty());page=stack.back();stack.pop_back();}
    void add(string name,string,string,Action act){page.rows[name]=act;}
    void click(string name){assert(!busy);auto act=page.rows.at(name);act();}
    void request(string m,string path,string,string,Result done,bool,size_t,string,bool,vector<string>,std::function<void(int)> error){
        assert(!busy);method=m;url=path;busy=true;accept=done;reject=error;
    }
    void reply(const string& id,int pos,bool played=false){
        assert(busy);busy=false;auto onDone=std::move(accept);reject={};
        onDone("{\"Id\":\""+id+"\",\"UserData\":{\"PlaybackPositionTicks\":"+
            std::to_string(pos*10000LL)+",\"Played\":"+(played?"true":"false")+"}}");
    }
    void error(){assert(busy);busy=false;auto fail=std::move(reject);accept={};fail(503);}
#include "../native/offline.hpp"

    void queue(string id){
        string path="Downloads/"+id+".mp4";
        std::ofstream(path)<<"x";
        assert(storeOffline({path,"jellyfin","i:"+id,account,1,12000,60000,true,0,false}));
    }
    OfflineCopy state(string id){return loadOffline("Downloads/"+id+".mp4");}
    void start(){queue("a");queue("b");offlineMenu(false);click("Sync all");}
};

int main(){
    assert(mkdir("Downloads",0700)==0);
    Console c;
    Json movie(cJSON_Parse(R"({"MediaContainer":{"Metadata":[{"duration":61000}]}})"),cJSON_Delete);
    assert(Console::offlineLengthMatches(movie.get(),true,60000));
    assert(!Console::offlineLengthMatches(movie.get(),true,45000));
    c.start();
    c.busy=false;
    auto changed=std::move(c.accept);
    changed(R"({"Id":"a","RunTimeTicks":450000000,"UserData":{"PlaybackPositionTicks":0,"Played":false}})");
    assert(!c.busy && c.method=="GET" && c.state("a").pending && c.page.title=="Playback sync paused");
    c.click("Stop sync");
    c.start();c.reply("a",31000);c.click("Keep server position");c.reply("a",33000);
    assert(!c.busy && c.page.title=="Review playback");
    c.click("Keep server position");c.reply("a",33000);
    assert(!c.state("a").pending && c.state("a").position==33000 && c.busy);
    c.reply("b",0);assert(c.method=="POST");c.error();
    assert(c.state("b").pending && c.page.title=="Playback sync paused");
    c.click("Retry");assert(c.method=="GET");
    c.reply("b",12000);assert(!c.busy && !c.state("b").pending && c.page.hint=="Synced 2 of 2 updates");
    c.start();c.reply("a",0,true);c.click("Skip for now");
    c.reply("b",32000);c.click("Use PS5 position");c.reply("b",32000);
    assert(c.method=="POST");c.reply("b",12000);
    assert(!c.busy && c.state("a").pending && !c.state("b").pending && c.page.hint.find("1 of 2")!=string::npos);
    c.start();c.error();c.click("Stop sync");assert(!c.busy && c.state("a").pending && c.state("b").pending);
    c.start();c.account=string(64,'b');c.reply("a",0);
    assert(!c.busy && c.page.title=="Playback sync paused");
    c.click("Skip for now");assert(!c.busy && c.page.title=="Playback sync paused");
    c.click("Skip for now");assert(!c.busy && c.state("a").pending && c.state("b").pending);
}

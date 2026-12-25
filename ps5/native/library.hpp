// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <algorithm>
#include <cctype>
#include <cstdint>
#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <vector>
#include <map>
#include <zlib.h>
#if defined(EVO_TARGET_PS5) || defined(PLZ_UNARR_TEST)
#include <unarr.h>
#include <archive.h>
#include <archive_entry.h>
#include <webp/decode.h>
#endif
#include <libxml/parser.h>
#include <libxml/HTMLparser.h>

namespace plz {
using std::string;
using std::vector;
inline string extension(const string& name) {
    auto n=name.find_last_of('.');
    string ext=n==string::npos ? "" : name.substr(n+1);
    for(char& ch:ext) ch=char(std::tolower((unsigned char)ch));
    return ext;
}
inline bool oneOf(const string& s, const char* set) {
    return !s.empty() && string(set).find("|"+s+"|")!=string::npos && s.find('|')==string::npos;
}
inline bool web(const string& s) {
    if(s.size()>1900 || (s.compare(0,8,"https://") && s.compare(0,7,"http://"))) return false;
    auto start=s.find("://")+3, end=s.find_first_of("/?#",start);
    if(s.size()==start || end==start || s.substr(start,end-start).find('@')!=string::npos) return false;
    for(unsigned char c:s) if(c<=32 || c==127 || c=='\\') return false;
    return true;
}
inline string encode(const string& text) {
    string out;
    for(unsigned char c:text) {
        if(std::isalnum(c)||c=='.'||c=='-'||c=='_'||c=='~') out+=char(c);
        else {char buf[4];std::snprintf(buf,4,"%%%02X",c);out+=buf;}
    }
    return out;
}
inline bool natural(const string& a, const string& b) {
    size_t i=0,j=0;
    while(i<a.size() && j<b.size()) {
        if(std::isdigit((unsigned char)a[i]) && std::isdigit((unsigned char)b[j])) {
            size_t x=i,y=j;
            while(i<a.size() && std::isdigit((unsigned char)a[i])) ++i;
            while(j<b.size() && std::isdigit((unsigned char)b[j])) ++j;
            while(x<i && a[x]=='0') ++x;
            while(y<j && b[y]=='0') ++y;
            if(i-x!=j-y) return i-x<j-y;
            int diff=a.compare(x,i-x,b,y,j-y);
            if(diff) return diff<0;
        } else {
            int ca=std::tolower((unsigned char)a[i++]), cb=std::tolower((unsigned char)b[j++]);
            if(ca!=cb) return ca<cb;
        }
    }
    return i==a.size() && j!=b.size();
}

using Document=std::unique_ptr<xmlDoc, decltype(&xmlFreeDoc)>;
inline Document xml(const string& src, bool html=false) {
    if(src.empty() || src.size()>8*1024*1024 || src.find("<!ENTITY")!=string::npos ||
       src.find('\0')!=string::npos) return Document(nullptr,xmlFreeDoc);
    int flags=XML_PARSE_NONET|XML_PARSE_NOERROR|XML_PARSE_NOWARNING|XML_PARSE_COMPACT;
    return Document(html ? htmlReadMemory(src.data(),(int)src.size(),nullptr,"UTF-8",flags|HTML_PARSE_RECOVER)
                         : xmlReadMemory(src.data(),(int)src.size(),nullptr,nullptr,flags),xmlFreeDoc);
}
inline bool tag(xmlNode* n,const char* name) {
    return n && n->type==XML_ELEMENT_NODE && !xmlStrcasecmp(n->name,BAD_CAST name);
}
inline string takeXml(xmlChar* p) {
    if(!p) return {};
    string text(reinterpret_cast<char*>(p)); xmlFree(p);
    return text;
}
inline string attr(xmlNode* n,const char* key) {return takeXml(xmlGetProp(n,BAD_CAST key));}
template<class Fn> void visit(xmlNode* node, const Fn& fn) {
    for(auto n=node;n;n=n->next) {
        if(n->type==XML_ELEMENT_NODE && fn(n)) visit(n->children,fn);
    }
}
struct Episode {string title,url,date,mime;size_t bytes=0;};
inline vector<Episode> episodes(const string& src) {
    vector<Episode> out;
    auto doc=xml(src);
    if(!doc) return out;
    visit(xmlDocGetRootElement(doc.get()),[&](xmlNode* n){
        if(!tag(n,"item") && !tag(n,"entry")) return true;
        if(out.size()>=500) return false;
        Episode e;
        for(auto c=n->children;c;c=c->next) {
            if(tag(c,"title")) e.title=takeXml(xmlNodeGetContent(c));
            if(tag(c,"pubDate") || tag(c,"published")) e.date=takeXml(xmlNodeGetContent(c));
            bool link=tag(c,"link") && attr(c,"rel")=="enclosure";
            if(tag(c,"enclosure") || (tag(c,"content") && attr(c,"type").find("audio/")==0) || link){
                e.url=attr(c,link?"href":"url");e.mime=attr(c,"type");
                string length=attr(c,"length");
                e.bytes=0;
                if(!length.empty() && length.size()<=13 && length.find_first_not_of("0123456789")==string::npos)
                    for(char c:length)e.bytes=e.bytes*10+(c-'0');
            }
        }
        if(web(e.url) && !e.title.empty()) out.push_back(e);
        return false;
    });
    return out;
}

// EPUB and CBZ share ZIP. Never unpack paths to disk. Read a bounded central
// directory, then inflate one selected member with length and CRC checks.
struct Archive {
    struct Entry {uint32_t offset,packed,size,crc; unsigned method;};
    std::map<string,Entry> entries;
    string path;
    using File=std::unique_ptr<FILE,int (*)(FILE*)>;
    static unsigned u16(const char* p){return (unsigned char)p[0] | ((unsigned char)p[1]<<8);}
    static uint32_t u32(const char* p){return u16(p) | (uint32_t(u16(p+2))<<16);}
    static bool safe(const string& s){
        return !s.empty() && s.front()!='/' && s.find('\0')==string::npos && s.find('\\')==string::npos &&
               ("/"+s+"/").find("/../")==string::npos;
    }
#if defined(EVO_TARGET_PS5) || defined(PLZ_UNARR_TEST)
    // RAR5 is a streaming format. Retain only the validated entry number,
    // rechecking the name, size and stream checksum when a page is selected.
    // No archive member is ever extracted into the filesystem.
    struct Rar5 {
        std::unique_ptr<struct archive,decltype(&archive_read_free)> reader{archive_read_new(),archive_read_free};
        File input;
        explicit Rar5(const string& filename):input(std::fopen(filename.c_str(),"rb"),std::fclose){
            if(!reader || !input || archive_read_support_format_rar5(reader.get())!=ARCHIVE_OK ||
               archive_read_open_FILE(reader.get(),input.get())!=ARCHIVE_OK)reader.reset();
        }
        ~Rar5(){reader.reset();}
        static bool acceptable(archive_entry *e){
            auto n=archive_entry_pathname(e);
            return n && std::strlen(n)<=1024 && safe(n) && archive_entry_filetype(e)==AE_IFREG &&
                !archive_entry_hardlink(e) && !archive_entry_symlink(e) && !archive_entry_is_encrypted(e) &&
                archive_entry_size_is_set(e) && archive_entry_size(e)>0 && archive_entry_size(e)<=(16<<20);
        }
    };
    bool indexRar5(){
        Rar5 file(path);
        auto *a=file.reader.get();if(!a)return false;
        std::map<string,Entry> items;
        archive_entry *e=nullptr;
        for(unsigned i=0;i<=8192;i++){
            int rc=archive_read_next_header(a,&e);
            if(rc==ARCHIVE_EOF){entries.swap(items);return !entries.empty();}
            if(rc!=ARCHIVE_OK || i==8192)return false;
            if(Rar5::acceptable(e))items.emplace(archive_entry_pathname(e),Entry{i,0,uint32_t(archive_entry_size(e)),0,100});
            if(archive_read_data_skip(a)!=ARCHIVE_OK)return false;
        }
        return false;
    }
    string readRar5(const string& name,const Entry& expected)const{
        Rar5 file(path);
        auto *a=file.reader.get();if(!a)return {};
        archive_entry *e=nullptr;
        for(unsigned i=0;i<=expected.offset;i++){
            if(archive_read_next_header(a,&e)!=ARCHIVE_OK)return {};
            if(i<expected.offset && archive_read_data_skip(a)!=ARCHIVE_OK)return {};
        }
        if(!Rar5::acceptable(e) || archive_entry_size(e)!=expected.size || name!=archive_entry_pathname(e))return {};
        string data(expected.size,'\0');size_t read=0;
        while(read<data.size()){
            auto n=archive_read_data(a,data.data()+read,data.size()-read);
            if(n<=0)return {};
            read+=(size_t)n;
        }
        char last;
        if(archive_read_data(a,&last,1)!=0)return {};
        return data;
    }
    struct Compressed {
        std::unique_ptr<ar_stream,decltype(&ar_close)> file;
        std::unique_ptr<ar_archive,decltype(&ar_close_archive)> archive;
        explicit Compressed(const string& path):
            file(ar_open_file(path.c_str()),ar_close),
            archive(!file?nullptr:extension(path)=="cb7"?ar_open_7z_archive(file.get()):
                    ar_open_rar_archive(file.get()),ar_close_archive){}
    };
    bool indexComic(){
        Compressed data(path);
        auto *a=data.archive.get();
        if(!a)return false;
        for(int n=0;n<8192 && ar_parse_entry(a);++n){
            size_t bytes=ar_entry_get_size(a);
            auto off=ar_entry_get_offset(a);
            const char* name=ar_entry_get_name(a);
            if(!name || std::strlen(name)>1024 || off<0 || off>2147483647 ||
               !bytes || bytes>(16u<<20) || !safe(name))continue;
            entries[name]={uint32_t(off),0,uint32_t(bytes),0,99};
        }
        return !entries.empty();
    }
    string extractComic(const string& name,const Entry& e)const{
        Compressed data(path);
        auto *a=data.archive.get();
        if(!a || !ar_parse_entry_at(a,e.offset) || ar_entry_get_size(a)!=e.size)return {};
        const char *actual=ar_entry_get_name(a);
        if(!actual || actual!=name)return {};
        string result(e.size,'\0');
        return ar_entry_uncompress(a,result.data(),e.size)?result:string{};
    }
#endif
    bool open(const string& file) {
        entries.clear();path=file;
        File f(std::fopen(file.c_str(),"rb"),std::fclose);
        if(!f || std::fseek(f.get(),0,SEEK_END)) return false;
        long len=std::ftell(f.get());
        if(len<22 || len>2147483647L) return false;
#if defined(EVO_TARGET_PS5) || defined(PLZ_UNARR_TEST)
        if(extension(file)=="cbr"){
            unsigned char sig[8];
            if(std::fseek(f.get(),0,SEEK_SET) || std::fread(sig,1,8,f.get())!=8)return false;
            if(!std::memcmp(sig,"Rar!\x1a\x07\x01\x00",8))return indexRar5();
            return indexComic();
        }
        if(extension(file)=="cb7")return indexComic();
#endif
        string tail(std::min(len,65557L),'\0');
        if(std::fseek(f.get(),len-(long)tail.size(),SEEK_SET) ||
           std::fread(tail.data(),1,tail.size(),f.get())!=tail.size()) return false;
        auto i=tail.rfind("PK\005\006");
        if(i==string::npos || i+22>tail.size()) return false;
        auto end=tail.data()+i; unsigned count=u16(end+10);
        if(u32(end+4) || !count || count>8192 || uint64_t(u32(end+16))+u32(end+12)>(uint64_t)len ||
           u32(end+12)>8*1024*1024 || std::fseek(f.get(),u32(end+16),SEEK_SET)) return false;
        std::map<string,Entry> items;
        for(unsigned k=0;k<count;++k) {
            char d[46];
            if(std::fread(d,1,46,f.get())!=46 || u32(d)!=0x02014b50 || u16(d+28)>1024) return false;
            string name(u16(d+28),'\0');
            if(std::fread(name.data(),1,name.size(),f.get())!=name.size() ||
               std::fseek(f.get(),u16(d+30)+u16(d+32),SEEK_CUR)) return false;
            if(!safe(name)||name.back()=='/'||(u16(d+8)&1)||(u16(d+10)!=0 && u16(d+10)!=8)) continue;
            items[name]={u32(d+42),u32(d+20),u32(d+24),u32(d+16),u16(d+10)};
        }
        entries.swap(items);
        return !entries.empty();
    }
    string read(const string& name,size_t cap=4u<<20) const {
        auto it=entries.find(name);
        if(it==entries.end())return {};
        const Entry& e=it->second;
        if(!e.size || e.size>cap)return {};
#if defined(EVO_TARGET_PS5) || defined(PLZ_UNARR_TEST)
        if(e.method==100)return readRar5(name,e);
        if(e.method==99)return extractComic(name,e);
#endif
        if(e.packed>cap || !e.packed) return {};
        File f(std::fopen(path.c_str(),"rb"),std::fclose);
        char h[30];
        if(!f || std::fseek(f.get(),e.offset,SEEK_SET) || std::fread(h,1,30,f.get())!=30 ||
           u32(h)!=0x04034b50 || u16(h+8)!=e.method || (u16(h+6)&1) ||
           std::fseek(f.get(),u16(h+26)+u16(h+28),SEEK_CUR)) return {};
        string data(e.packed,'\0'),result;
        if(std::fread(data.data(),1,data.size(),f.get())!=data.size()) return {};
        if(e.method==0) result.swap(data);
        else {
            result.resize(e.size);
            z_stream z{};
            z.next_in=reinterpret_cast<Bytef*>(data.data());z.avail_in=e.packed;
            z.next_out=reinterpret_cast<Bytef*>(result.data());z.avail_out=e.size;
            if(inflateInit2(&z,-MAX_WBITS)!=Z_OK) return {};
            int rc=inflate(&z,Z_FINISH);inflateEnd(&z);
            if(rc!=Z_STREAM_END || z.total_out!=e.size) return {};
        }
        if(result.size()!=e.size || crc32(0,reinterpret_cast<const Bytef*>(result.data()),e.size)!=e.crc) return {};
        return result;
    }
    vector<string> comic() const {
        vector<string> pages;
        for(auto& e:entries) if(oneOf(extension(e.first),"|jpeg|jpg|png|bmp|webp|") &&
            e.first.find("__MACOSX/")==string::npos) pages.push_back(e.first);
        std::sort(pages.begin(),pages.end(),natural);
        return pages;
    }
    // Resolve only existing members of this archive, never filesystem paths.
    string localFile(const string& source,string ref)const{
        ref=ref.substr(0,ref.find_first_of("?#"));
        if(ref.empty() || ref[0]=='/' || ref.find_first_of(":\\")!=string::npos)return {};
        string decoded;
        for(size_t i=0;i<ref.size();i++){
            if(ref[i]!='%'){decoded+=ref[i];continue;}
            if(i+2>=ref.size() || !std::isxdigit((unsigned char)ref[i+1]) || !std::isxdigit((unsigned char)ref[i+2]))return {};
            int c=(int)std::strtol(ref.substr(i+1,2).c_str(),nullptr,16);
            if(!c || c==47 || c==92)return {};
            decoded+=char(c);i+=2;
        }
        string result=source.substr(0,source.rfind('/')+1);
        size_t start=0;
        while(start<decoded.size()){
            size_t end=decoded.find('/',start);
            auto part=decoded.substr(start,end-start);
            if(part==".."){
                if(result.empty())return {};
                result.pop_back();result.resize(result.rfind('/')+1);
            }else if(!part.empty() && part!="."){
                result+=part;
                if(end!=string::npos)result+='/';
            }
            if(end==string::npos)break;
            start=end+1;
        }
        return safe(result) && entries.count(result)?result:"";
    }
    // Use the same logical rows for rendering, search hits, bookmarks and resume.
    // Only member names are retained. Decode the selected illustration on demand.
    vector<string> chapterRows(const string& chapter,const string& raw,size_t width,
                               std::map<int,string>& images) const;
    vector<string> spine() const {
        string opfPath;
        auto doc=xml(read("META-INF/container.xml"));
        if(!doc)return {};
        visit(xmlDocGetRootElement(doc.get()),[&](xmlNode* n){
            if(tag(n,"rootfile") && opfPath.empty()) opfPath=attr(n,"full-path");
            return true;
        });
        if(!safe(opfPath)) return {};
        auto opf=xml(read(opfPath));
        if(!opf)return {};
        std::map<string,string> items;
        vector<string> ids,chapters;
        visit(xmlDocGetRootElement(opf.get()),[&](xmlNode* n){
            if(items.size()>8192 || ids.size()>8192) return false;
            if(tag(n,"item")) items[attr(n,"id")]=attr(n,"href");
            if(tag(n,"itemref") && attr(n,"linear")!="no") ids.push_back(attr(n,"idref"));
            return true;
        });
        for(const auto& id:ids) {
            auto it=items.find(id);
            if(it==items.end())continue;
            auto file=localFile(opfPath,it->second);
            if(!file.empty())chapters.push_back(file);
        }
        return chapters;
    }
};
inline void flatten(xmlNode* node,string& text) {
    for(auto n=node;n && text.size()<4*1024*1024;n=n->next) {
        if(n->type==XML_TEXT_NODE && n->content) text+=reinterpret_cast<const char*>(n->content);
        if(n->type!=XML_ELEMENT_NODE || tag(n,"head") || tag(n,"script") || tag(n,"style")) continue;
        flatten(n->children,text);
        if(tag(n,"p") || tag(n,"br") || tag(n,"div") || tag(n,"li") || tag(n,"h1") || tag(n,"h2")) text+='\n';
    }
}
inline vector<string> lines(const string& src,bool markup,size_t width) {
    string text;
    if(markup){auto doc=xml(src,true);if(doc)flatten(xmlDocGetRootElement(doc.get()),text);}
    else text=src;
    vector<string> out;string line;
    auto flush=[&]{if(!line.empty())out.push_back(line);line.clear();};
    for(unsigned char c:text) {
        if(out.size()>=60000) break;
        if(c=='\n'){flush();continue;}
        if(c<32 || c==' '){if(!line.empty() && line.back()!=' ')line+=' ';continue;}
        if(line.size()>=width && (c&0xc0)!=0x80){
            auto s=line.rfind(' ');
            if(s!=string::npos && s>width/2){out.push_back(line.substr(0,s));line.erase(0,s+1);}
            else flush();
        }
        line+=char(c);
    }
    flush();return out;
}
inline vector<string> Archive::chapterRows(const string& chapter,const string& raw,size_t width,
                                            std::map<int,string>& images) const {
    images.clear();
    auto doc=xml(raw);
    if(!doc)doc=xml(raw,true);
    if(!doc)return {};
    vector<string> rows;
    string buffer;
    auto flush=[&]{
        for(auto& row:lines(buffer,false,width)){
            if(rows.size()>=60000)break;
            rows.push_back(std::move(row));
        }
        buffer.clear();
    };
    auto walk=[&](auto&& self,xmlNode* node)->void{
        for(auto n=node;n && rows.size()<60000;n=n->next){
            if(n->type==XML_TEXT_NODE && n->content)buffer+=reinterpret_cast<const char*>(n->content);
            if(n->type!=XML_ELEMENT_NODE || tag(n,"head") || tag(n,"style") || tag(n,"script") ||
               tag(n,"noscript") || tag(n,"defs") || tag(n,"title") || tag(n,"template"))continue;
            if(tag(n,"img") || tag(n,"image")){
                auto ref=attr(n,tag(n,"img")?"src":"href");
                if(ref.empty())ref=attr(n,"xlink:href");
                auto member=localFile(chapter,ref);
                auto alt=attr(n,"alt");
                if(!oneOf(extension(member),"|png|jpg|jpeg|bmp|webp|")){
                    buffer+=alt;continue;
                }
                flush();
                if(rows.size()>=60000)return;
                images.emplace(int(rows.size()),std::move(member));
                rows.push_back(alt.empty()?"Illustration "+std::to_string(images.size()):alt);
                continue;
            }
            self(self,n->children);
            if(tag(n,"p") || tag(n,"br") || tag(n,"div") || tag(n,"li") || tag(n,"h1") ||
               tag(n,"h2") || tag(n,"h3") || tag(n,"figcaption") || tag(n,"tr"))buffer+='\n';
        }
    };
    walk(walk,xmlDocGetRootElement(doc.get()));
    flush();
    return rows;
}
} // namespace plz

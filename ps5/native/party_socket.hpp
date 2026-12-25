// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
// RFC 6455 client for OpenWatchParty. A single background owner performs
// DNS, connect, TLS and framing. Only bounded text queues cross to the UI.
#include "evo_net.h"
#include <openssl/ssl.h>
#include <openssl/rand.h>
#include <openssl/evp.h>
#include <openssl/x509v3.h>
#include <poll.h>
#include <sys/socket.h>
#include <netdb.h>
#include <unistd.h>
#include <atomic>
#include <chrono>
#include <cctype>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

namespace plz {
class PartySocket {
    using Text=std::string;
    using Clock=std::chrono::steady_clock;
    static constexpr size_t limit=65536;
    std::thread worker;
    std::mutex lock;
    std::deque<Text> input,output;
    std::atomic<bool> stop{false},done{true},opened{false};
    int fd=-1;
    SSL *tls=nullptr;
    Text buffer,fragment;
    bool continued=false;
    Clock::time_point last;
    static Text encode(const unsigned char *p,int n){
        unsigned char out[64];
        int bytes=EVP_EncodeBlock(out,p,n);
        return Text(reinterpret_cast<char*>(out),bytes);
    }
    bool writeAll(const Text& message){
        size_t sent=0;
        while(sent<message.size()){
            int n=SSL_write(tls,message.data()+sent,int(message.size()-sent));
            if(n<=0)return false;
            sent+=size_t(n);
        }
        return true;
    }
    bool readSome(){
        char piece[4096];
        int n=SSL_read(tls,piece,sizeof piece);
        if(n<=0 || buffer.size()+size_t(n)>limit+sizeof piece+10)return false;
        buffer.append(piece,n);last=Clock::now();return true;
    }
    static Text lower(Text s){
        for(char &c:s)c=char(std::tolower(static_cast<unsigned char>(c)));
        return s;
    }
    bool upgrade(const Text& host,const Text& path){
        unsigned char nonce[16];
        if(RAND_bytes(nonce,sizeof nonce)!=1)return false;
        Text key=encode(nonce,sizeof nonce);
        Text request="GET "+path+"/v1/ws HTTP/1.1\r\nHost: "+host+"\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                     "Sec-WebSocket-Version: 13\r\nSec-WebSocket-Key: "+key+"\r\n\r\n";
        if(!writeAll(request))return false;
        Text seed=key+"258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
        unsigned char digest[EVP_MAX_MD_SIZE];unsigned len=0;
        if(EVP_Digest(seed.data(),seed.size(),digest,&len,EVP_sha1(),nullptr)!=1 || len!=20)return false;
        size_t end;
        auto started=Clock::now();
        while((end=buffer.find("\r\n\r\n"))==Text::npos){
            if(stop || buffer.size()>8192 || Clock::now()-started>std::chrono::seconds(10) || !readSome())return false;
        }
        if(end>8192 || buffer.rfind("HTTP/1.1 101 ",0)!=0)return false;
        bool upgrade=false,connection=false,accept=false;
        for(size_t pos=buffer.find("\r\n")+2;pos<end;){
            size_t next=buffer.find("\r\n",pos),colon=buffer.find(':',pos);
            if(colon>=next)return false;
            Text name=lower(buffer.substr(pos,colon-pos)),value=buffer.substr(colon+1,next-colon-1);
            value.erase(0,value.find_first_not_of(" \t"));
            value.erase(value.find_last_not_of(" \t")+1);
            if(name=="sec-websocket-accept"){
                if(accept || value!=encode(digest,len))return false;
                accept=true;
            }
            if(name=="upgrade")upgrade=lower(value)=="websocket";
            if(name=="connection"){
                Text tokens=","+lower(value)+",";
                for(size_t i=0;i<tokens.size();)if(tokens[i]==' ' || tokens[i]=='\t')tokens.erase(i,1);else ++i;
                connection=tokens.find(",upgrade,")!=Text::npos;
            }
            if(name=="sec-websocket-extensions" || name=="sec-websocket-protocol")return false;
            pos=next+2;
        }
        buffer.erase(0,end+4);
        return upgrade && connection && accept;
    }
    bool frame(int op,const Text& data){
        unsigned char mask[4];
        if(data.size()>=limit || RAND_bytes(mask,sizeof mask)!=1)return false;
        Text bytes(1,char(128|op));
        if(data.size()<126)bytes+=char(128|data.size());
        else{bytes+=char(254);bytes+=char(data.size()>>8);bytes+=char(data.size()&255);}
        bytes.append(reinterpret_cast<char*>(mask),4);
        for(size_t i=0;i<data.size();++i)bytes+=char(static_cast<unsigned char>(data[i])^mask[i%4]);
        return writeAll(bytes);
    }
    bool process(){
        while(buffer.size()>=2){
            auto p=reinterpret_cast<const unsigned char*>(buffer.data());
            bool final=p[0]&128;
            int op=p[0]&15;
            if((p[0]&112) || (p[1]&128))return false;
            size_t length=p[1],offset=2;
            if(op>=8 && (!final || length>125))return false;
            if(length==126 || length==127){
                size_t bytes=length==126?2:8;
                if(buffer.size()<bytes+2)return true;
                length=0;
                for(size_t i=0;i<bytes;i++){
                    length=(length<<8)|p[offset++];
                    if(length>limit)return false;
                }
                if(length<(bytes==2?126u:65536u))return false;
            }
            if(buffer.size()<offset+length)return true;
            Text data=buffer.substr(offset,length);buffer.erase(0,offset+length);
            if(op==8){frame(8,data);return false;}
            if(op==9){if(!frame(10,data))return false;continue;}
            if(op==10)continue;
            if(op!=(continued?0:1) || fragment.size()+length>limit)return false;
            fragment+=data;continued=!final;
            if(final){
                std::lock_guard<std::mutex> guard(lock);
                if(input.size()>=32)return false;
                input.emplace_back(std::move(fragment));fragment.clear();
            }
        }
        return true;
    }
    void run(const Text& host,const Text& port,const Text& path){
        addrinfo hints{},*addresses=nullptr;
        hints.ai_family=AF_INET;hints.ai_socktype=SOCK_STREAM;
        if(getaddrinfo(host.c_str(),port.c_str(),&hints,&addresses) || !addresses)return;
        fd=evo_net_connect_list(addresses,3500);freeaddrinfo(addresses);
        if(fd<0 || stop)return;
#ifdef SO_NOSIGPIPE
        int yes=1;setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&yes,sizeof yes);
#endif
        auto ctx=evo_net_get_ssl_ctx();
        if(!ctx || !(tls=SSL_new(ctx)))return;
        SSL_set_verify(tls,SSL_VERIFY_PEER,nullptr);
        if(!X509_VERIFY_PARAM_clear_flags(SSL_get0_param(tls),X509_V_FLAG_NO_CHECK_TIME) ||
           !SSL_set1_host(tls,host.c_str()) || !SSL_set_tlsext_host_name(tls,host.c_str()) ||
           !SSL_set_fd(tls,fd) || SSL_connect(tls)!=1 || SSL_get_verify_result(tls)!=X509_V_OK ||
           stop || !upgrade(port=="443"?host:host+":"+port,path))return;
        opened=true;
        while(process()){
            std::deque<Text> messages;
            bool finish;
            {
                std::lock_guard<std::mutex> guard(lock);
                messages.swap(output);finish=stop;
            }
            for(auto &msg:messages)if(!frame(1,msg))return;
            if(finish){frame(8,Text("\x03\xe8",2));return;}
            pollfd pfd{fd,POLLIN,0};
            int result=SSL_pending(tls)>0?1:poll(&pfd,1,25);
            if(result<0 || (result>0 && !readSome()) || Clock::now()-last>std::chrono::seconds(16))return;
        }
    }
public:
    ~PartySocket(){shutdown();}
    bool ready()const{return opened && !done;}
    bool finished()const{return done;}
    void closeSoon(){stop=true;}
    void shutdown(){closeSoon();if(worker.joinable())worker.join();}
    bool open(Text host,Text port="443",Text path=""){
        if(!done)return false;
        shutdown();
        input.clear();output.clear();buffer.clear();fragment.clear();continued=false;
        stop=false;opened=false;done=false;
        worker=std::thread([this,host,port,path]{
            run(host,port,path);
            if(tls){SSL_free(tls);tls=nullptr;}
            if(fd>=0){::close(fd);fd=-1;}
            done=true;
        });
        return true;
    }
    bool send(const Text& s){
        std::lock_guard<std::mutex> guard(lock);
        if(stop || done || s.size()>=limit || output.size()>=32)return false;
        output.push_back(s);return true;
    }
    std::deque<Text> drain(){
        std::deque<Text> batch;
        std::lock_guard<std::mutex> guard(lock);batch.swap(input);
        return batch;
    }
};
}

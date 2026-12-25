// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <atomic>
#include <cstdint>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#include <utility>

namespace plz {
class PcStream {
public:
    enum Phase {Idle,Waiting,Choose,Playing,Finished};
    struct State {
        Phase phase=Idle;
        std::string message;
        std::vector<std::pair<int,std::string>> choices;
        unsigned revision=0;
    };
    struct Pad {
        uint32_t keys=0;
        int lx=128,ly=128,rx=128,ry=128,lt=0,rt=0;
        struct Touch {uint16_t x=0,y=0;uint8_t id=0;};
        Touch touches[2]{};
        unsigned count=0;
        float acceleration[3]{},gyro[3]{};
        bool operator==(const Pad& b)const{
            return keys==b.keys && lx==b.lx && ly==b.ly && rx==b.rx && ry==b.ry && lt==b.lt && rt==b.rt;
        }
    };
    // Protocol callbacks run on worker threads. The pad-owning thread
    // drains the latest requested state once per input sample.
    struct Feedback {
        std::atomic<int> motors{-1},light{-1},sensors{-1};
        void reset(){motors=0;light=0x1000000;sensors=0;}
    };
    static Feedback& feedback();
    struct Quality {
        int height=2160,fps=60;
        bool hevc=true;
        bool valid()const{
            return (height==720 || height==1080 || height==1440 || height==2160) &&
                   (fps==30 || fps==60 || fps==120);
        }
        int bitrate()const{
            int rate=height==2160?80000:height==1440?40000:height==1080?20000:10000;
            return fps==120?rate*3/2:fps==30?rate*2/3:rate;
        }
    };
    struct Session;
private:
    State state;
    std::mutex lock;
    std::thread worker;
    std::atomic<bool> quit{false},done{true};
    std::atomic<int> selected{-1};
    std::atomic<bool> nativeVideo{false};
    std::vector<uint32_t> image;
    int width=0,height=0;
    bool fresh=false;
    Pad pad;
    void publish(Phase,std::string,std::vector<std::pair<int,std::string>> options={});
public:
    PcStream()=default;
    PcStream(const PcStream&)=delete;
    PcStream& operator=(const PcStream&)=delete;
    ~PcStream();
    // Empty host selects Steam discovery. Sunshine is always an explicit host.
    bool start(std::string directory,std::string host,int port,int audioSlot,Quality quality);
    bool changed(unsigned version,State& value);
    void choose(int id){selected=id;}
    bool picture(std::vector<uint32_t>& dst,int& w,int& h);
    void input(Pad next);
    void stop();
    bool hardware()const{return nativeVideo.load();}
    bool closing()const{return !done.load();}
};
}

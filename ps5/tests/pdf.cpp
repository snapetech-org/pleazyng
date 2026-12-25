// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/pdf.hpp"
#include <cassert>
#include <chrono>
#include <fstream>

static std::string stream(const std::string& color){
    auto contents=color+" rg 0 0 300 200 re f\nBT /F1 14 Tf 0 0 0 rg 12 12 Td (Page test) Tj ET\n";
    return "<< /Length "+std::to_string(contents.size())+" >>\nstream\n"+contents+"endstream";
}
static void makePdf(){
    const std::string page="<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 200] "
        "/Resources << /Font << /F1 7 0 R >> >> /Contents ";
    std::vector<std::string> objects={
        "<< /Type /Catalog /Pages 2 0 R >>",
        "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>",
        page+"5 0 R >>",page+"6 0 R >>",stream("1 0 0"),stream("0 0 1"),
        "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"};
    std::string pdf="%PDF-1.4\n",xref="xref\n0 8\n0000000000 65535 f \n";
    int i=0;
    for(auto& obj:objects){
        char entry[64];std::snprintf(entry,sizeof(entry),"%010zu 00000 n \n",pdf.size());xref+=entry;
        pdf+=std::to_string(++i)+" 0 obj\n"+obj+"\nendobj\n";
    }
    std::ofstream("pages.pdf",std::ios::binary)<<pdf<<xref<<"trailer\n<< /Size 8 /Root 1 0 R >>\nstartxref\n"<<pdf.size()<<"\n%%EOF\n";
}
int main(){
    makePdf();
    plz::PdfReader reader;
    auto wait=[&]{
        for(int i=0;i<30000 && !reader.ready;i++)std::this_thread::sleep_for(std::chrono::milliseconds(1));
        assert(reader.ready);
        return reader.take();
    };
    for(int index:{0,1,100,-1}){
        assert(reader.start("pages.pdf",index));
        assert(!reader.start("pages.pdf",0));
        assert(wait() && reader.success && reader.doc->pages==2);
        assert(reader.width==3840 && reader.height==2560 && reader.at==(index>0));
        assert(reader.pixels.at(1920+1280*3840)==(index>0?0xffff0000u:0xff0000ffu));
        assert(std::any_of(reader.pixels.begin(),reader.pixels.end(),[](uint32_t px){return px==0xff000000u;}));
    }
    assert(reader.start("pages.pdf",1));
    reader.close();assert(!wait() && !reader.doc && reader.pixels.empty());
    std::ofstream("broken.pdf")<<"invalid document";
    assert(reader.start("broken.pdf",0) && wait() && !reader.success && !reader.doc);
    std::puts("PDFium rendered both pages including text, clamped seeks, cancelled and rejected invalid input");
}

// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/library.hpp"
#include <fstream>
#include <cassert>

// Synthetic libarchive 7z and stored RAR4 fixtures with two named payloads.
int main(){
    auto check=[](const std::string& path,const std::string& hex){
        std::ofstream f(path,std::ios::binary);
        for(size_t i=0;i<hex.size();i+=2)f.put(char(std::stoi(hex.substr(i,2),nullptr,16)));
        f.close();
        plz::Archive doc;
        assert(doc.open(path));
        assert(doc.comic()==std::vector<std::string>({"2.jpg","10.png"}));
        assert(doc.read("10.png")=="ten");
        assert(doc.read("2.jpg")=="two");
        assert(doc.read("2.jpg",2).empty());
    };
    check("comic.cb7",
          "377abcaf271c000355904c7265000000000000002000000000000000ff7d9376003a194a224f2969"
          "97f404fffda090000000813307ae0fcef2b20c07c8438083815bffac76cf783f0e5bddf34e3937c3"
          "55b535944d3069444d21d637f4eb35ade57b4452bc2fa13be19a5ab111ad5a944dc9a582e9d19e66"
          "f6e3a25364c261fffffc8be00017061001095500070b01000123030101055d000080000c580a0140"
          "f090600000");
    check("rar5.cbr",
          "526172211a070100c51a333203010000019d6c851302020304032023ca391e00000631302e706e67"
          "74656e65bdd2f412020203040320668aca11000005322e6a706774776f19b23a3503050000");
    plz::Archive changed;
    assert(changed.open("rar5.cbr"));
    std::ofstream("rar5.cbr",std::ios::binary)<<"truncated";
    assert(changed.read("2.jpg").empty());
    check("comic.cbr",
          "526172211a0700cf907300000d00000000000000e61e740080260003000000030000000323ca391e"
          "00000000143006008081000031302e706e6774656e1b117400802500030000000300000003668aca"
          "11000000001430050080810000322e6a706774776f04b07b00000700");
}

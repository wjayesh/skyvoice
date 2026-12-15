#include "../Sources/Bubble.hpp"
#include <cassert>
int main(){
    Bubble b;
    b.observe("old",0,false);assert(b.take(3).empty());
    b.observe("",4,true); b.observe("part",5,false);
    assert(b.take(5.45).empty()); b.observe("complete",5.75,false);
    assert(b.take(6).empty()); assert(b.take(7)=="complete");
    b.observe("complete",8,false);assert(b.take(9).empty());
    b.observe("",10,true); b.observe("complete",11,false);
    assert(b.take(12)=="complete");
    b.observe("new",13,false);b.observe("",13.2,false);
    assert(b.take(15).empty());

    Bubble laptop, external;
    laptop.observe("previous",0,false);
    external.observe("",0,true);
    laptop.observe("previous",1,false);
    assert(laptop.take(2).empty());
    laptop.observe("replacement",3,false);
    external.observe("other display",3.1,false);
    laptop.observe("replacement",3.4,false);
    assert(laptop.take(3.6)=="replacement");
    assert(external.take(3.8)=="other display");
    // A bit of ink on the very first frame must not disable a whole display.
    Bubble ink;
    ink.observe("",0,false);
    ink.observe("a new reply",.1,false);
    assert(ink.take(.8)=="a new reply");
    ink.observe("",1,true);
    ink.observe("a new reply",1.1,false);
    assert(ink.take(2).empty());
}

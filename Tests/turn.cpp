#include "../Sources/Turn.hpp"
#include <cassert>
int main() {
    Reader reader;
    Turn first{"one","a",Phase::generating}, done{"one","a",Phase::completed};
    assert(!reader.observe({"one","old",Phase::completed},true)); // already visible
    assert(!reader.observe({"one","a",Phase::composing},true));
    assert(!reader.observe({"one","draft",Phase::completed},true));
    assert(!reader.observe(first,true));
    for (int i=0;i<50;++i) assert(!reader.observe(first,true));
    assert(reader.observe(done,true));
    assert(!reader.observe(done,true));
    assert(!reader.observe({"one","b",Phase::generating},true));
    assert(reader.observe({"one","b",Phase::completed},true));
    assert(!reader.observe(first,true));
    assert(!reader.observe({"other","a",Phase::completed},true));
    assert(!reader.observe(first,true));
    reader.reset();
    assert(!reader.observe(done,true));
    assert(!reader.observe(first,true));
    assert(!reader.observe(done,false));
    assert(!reader.observe(done,true));
    assert(!reader.observe(first,true));
    assert(!reader.observe(done,true)); // replay
    assert(!reader.observe({"one","unsafe",Phase::generating},false));
    assert(!reader.observe({"one","unsafe",Phase::completed},true));
    assert(!reader.observe({"","a",Phase::generating},true));
    assert(!reader.observe({"","a",Phase::completed},true));
}

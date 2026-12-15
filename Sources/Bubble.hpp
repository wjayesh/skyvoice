#pragma once
#include <string>

// One state machine per Skydive overlay. A frame can be blank, unreadable,
// or contain a candidate. ScreenCaptureKit may send only one static frame.
struct Bubble {
    bool initial=true;
    std::string pending, spoken;
    double changed=0, blank=-1;
    void observe(const std::string &text, double now, bool empty) {
        if (initial) {
            initial=false;
            // Suppress exactly the text visible on attachment. A replacement
            // may arrive without any intervening transparent frame.
            if (!empty) { spoken=text; return; }
        }
        if (empty) {
            pending.clear();
            if (blank<0) blank=now;
            return;
        }
        if (blank>=0 && now-blank>=.25) spoken.clear();
        blank=-1;
        if (text.empty() || text==spoken) {pending.clear(); return;}
        if (text!=pending) {pending=text; changed=now;}
    }
    std::string take(double now) {
        if (pending.empty() || now-changed<.55) return {};
        spoken=pending;
        pending.clear();
        return spoken;
    }
};

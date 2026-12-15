#pragma once
#include <vector>
#include <algorithm>
#include <cstdint>

enum class PanelReject : uint8_t {
    None = 0,
    TooMuchInk,
    TooManyRuns,
    TooSmall,
    LowFill,
    MultiplePanels,
};

static inline const char *panelRejectName(PanelReject r) {
    switch (r) {
        case PanelReject::None: return "none";
        case PanelReject::TooMuchInk: return "too_much_ink";
        case PanelReject::TooManyRuns: return "too_many_runs";
        case PanelReject::TooSmall: return "too_small";
        case PanelReject::LowFill: return "low_fill";
        case PanelReject::MultiplePanels: return "multi_panel";
    }
    return "unknown";
}

struct Panel {
    size_t left = 0, top = 0, right = 0, bottom = 0, pixels = 0;
    size_t width() const { return right - left; }
    size_t height() const { return bottom - top; }
    double fill() const {
        size_t area = width() * height();
        return area ? (double)pixels / (double)area : 0.0;
    }
    void merge(const Panel &other) {
        left = std::min(left, other.left);
        right = std::max(right, other.right);
        top = std::min(top, other.top);
        bottom = std::max(bottom, other.bottom);
        pixels += other.pixels;
    }
    bool idleControl(size_t scale = 0) const {
        // Skydive's idle floating control is about 53 x 43 points at 1x
        // (slightly larger if shadowed). Its rounded silhouette can itself be
        // misread as a letter when alone on an idle overlay.
        auto match = [&](size_t s) {
            return width() >= 48 * s && width() <= 60 * s &&
                   height() >= 38 * s && height() <= 50 * s &&
                   pixels >= .72 * width() * height() &&
                   pixels <= .92 * width() * height();
        };
        if (scale) return match(scale);
        return match(1) || match(2);
    }
    bool smallChrome(size_t scale = 0) const {
        // Compact secondary UI chrome (floating orb/control, close/copy icon,
        // badge, or pointer dot) that may coexist with a real reply bubble.
        size_t s = scale ? scale : 1;
        if (width() <= 16 * s && height() <= 16 * s) return true;
        auto match = [&](size_t sc) {
            return width() <= 72 * sc && height() <= 64 * sc &&
                   pixels >= .45 * width() * height();
        };
        if (scale) return match(scale);
        return match(1) || match(2);
    }
    bool decoration() const { return idleControl(0); }
};

struct PanelDiag {
    PanelReject reject = PanelReject::None;
    bool isTextBlock = false;
    size_t components = 0;
    size_t decorations = 0;
    size_t panels = 0;
    size_t glyphs = 0;
    size_t totalPixels = 0;
    size_t rejectW = 0, rejectH = 0, rejectPixels = 0;
};

// Join overlapping horizontal runs in consecutive rows. Reuse existing roots on
// row merges so large or shadowed panels stay fast and bounded in memory.
// Supports both solid/filled reply bubbles and localized floating/translucent
// text blocks (whose glass backdrop has alpha <= 20), while rejecting opaque
// full-screen fills, hollow wireframes, and genuinely multi-panel layouts.
static bool isolatePanel(const uint8_t *base, size_t w, size_t h, size_t stride,
                         Panel &result, size_t scale = 0, PanelDiag *diag = nullptr) {
    if (diag) *diag = {};
    struct Run { size_t left, right, id; };
    std::vector<Run> previous, current;
    std::vector<Panel> parts;
    std::vector<size_t> parent;
    auto root = [&](size_t i) {
        while (parent[i] != i) { parent[i] = parent[parent[i]]; i = parent[i]; }
        return i;
    };
    size_t total = 0;
    for (size_t y = 0; y < h; y++) {
        auto row = base + y * stride;
        current.clear();
        size_t p = 0;
        for (size_t x = 0; x < w;) {
            if (row[4 * x + 3] <= 20) { ++x; continue; }
            size_t left = x;
            while (x < w && row[4 * x + 3] > 20) ++x;
            total += x - left;
            if (total > w * h / 2) {
                if (diag) { diag->reject = PanelReject::TooMuchInk; diag->totalPixels = total; }
                return false;
            }
            while (p < previous.size() && previous[p].right <= left) ++p;
            size_t id = SIZE_MAX;
            for (size_t j = p; j < previous.size() && previous[j].left < x; ++j) {
                size_t other = root(previous[j].id);
                if (id == SIZE_MAX) {
                    id = other;
                    parts[id].merge({left, y, x, y + 1, x - left});
                } else if (other != id) {
                    if (other < id) std::swap(id, other);
                    parts[id].merge(parts[other]);
                    parent[other] = id;
                }
            }
            if (id == SIZE_MAX) {
                if (parts.size() >= 32768) {
                    if (diag) { diag->reject = PanelReject::TooManyRuns; diag->totalPixels = total; }
                    return false;
                }
                id = parts.size();
                parts.push_back({left, y, x, y + 1, x - left});
                parent.push_back(id);
            }
            current.push_back({left, x, id});
        }
        current.swap(previous);
    }

    size_t s = scale ? scale : 1;
    size_t noisePixels = 64 * s * s;
    size_t minGlyphPixels = 4 * s * s;
    std::vector<Panel> candidates;
    std::vector<Panel> glyphParts;
    for (size_t i = 0; i < parts.size(); ++i) {
        if (parent[i] != i) continue;
        const auto &part = parts[i];
        if (part.pixels < minGlyphPixels) continue;
        if (part.idleControl(scale)) {
            if (diag) diag->decorations++;
            continue;
        }
        if (part.width() <= w / 2 && part.height() <= 48 * s) {
            glyphParts.push_back(part);
        }
        if (part.pixels <= noisePixels) continue;
        if (part.width() <= 16 * s && part.height() <= 16 * s) {
            if (diag) diag->decorations++;
            continue;
        }
        if (diag) diag->components++;
        candidates.push_back(part);
    }
    if (diag) {
        diag->totalPixels = total;
        diag->glyphs = glyphParts.size();
    }

    // Stage 1: Look for an isolated filled reply panel.
    if (!candidates.empty()) {
        std::vector<Panel> kept = candidates;
        if (kept.size() > 1) {
            std::vector<Panel> primary;
            for (const auto &part : kept) {
                if (part.smallChrome(scale)) {
                    if (diag) diag->decorations++;
                    continue;
                }
                primary.push_back(part);
            }
            if (!primary.empty()) kept.swap(primary);
        }

        // Accept a clean single solid panel directly. If there are multiple
        // large components or a single low-fill component that are all
        // text-line height (<= 48*s), let Stage 2 cluster nearby text lines
        // before deciding whether the layout is genuinely multi-panel/low-fill.
        bool hasLargePanel = false;
        bool allTextLineHeight = !kept.empty();
        for (const auto &part : kept) {
            if (part.width() > 72 * s || part.height() > 64 * s) hasLargePanel = true;
            if (part.height() > 48 * s || part.width() > w / 2) allTextLineHeight = false;
        }
        if (kept.size() == 1 && kept[0].width() >= 28 * s &&
            kept[0].height() >= 18 * s && kept[0].fill() >= .55 &&
            (kept[0].height() > 48 * s || glyphParts.size() <= 2)) {
            if (diag) diag->panels = 1;
            result = kept[0];
            return true;
        }
        if (hasLargePanel && !allTextLineHeight) {
            if (diag) diag->panels = kept.size();
            if (kept.size() > 1) {
                if (diag) {
                    diag->reject = PanelReject::MultiplePanels;
                    diag->rejectW = kept[1].width();
                    diag->rejectH = kept[1].height();
                    diag->rejectPixels = kept[1].pixels;
                }
                return false;
            }
            const auto &part = kept[0];
            if (part.width() < 28 * s || part.height() < 18 * s) {
                if (diag) {
                    diag->reject = PanelReject::TooSmall;
                    diag->rejectW = part.width();
                    diag->rejectH = part.height();
                    diag->rejectPixels = part.pixels;
                }
                return false;
            }
            if (part.pixels < .55 * part.width() * part.height()) {
                if (diag) {
                    diag->reject = PanelReject::LowFill;
                    diag->rejectW = part.width();
                    diag->rejectH = part.height();
                    diag->rejectPixels = part.pixels;
                }
                return false;
            }
            result = part;
            return true;
        }
    }

    // Stage 2: Floating / translucent-glass text reply where only glyphs,
    // word blobs, or merged text-line strips exceed alpha > 20. Cluster nearby
    // boxes within normal word/line spacing and require one localized block.
    if (!glyphParts.empty()) {
        size_t n = glyphParts.size();
        std::vector<size_t> gp(n);
        for (size_t i = 0; i < n; ++i) gp[i] = i;
        auto groot = [&](size_t i) {
            while (gp[i] != i) { gp[i] = gp[gp[i]]; i = gp[i]; }
            return i;
        };
        size_t padX = 28 * s, padY = 28 * s;
        for (size_t i = 0; i < n; ++i) {
            for (size_t j = i + 1; j < n; ++j) {
                const auto &a = glyphParts[i], &b = glyphParts[j];
                if (a.left <= b.right + padX && b.left <= a.right + padX &&
                    a.top <= b.bottom + padY && b.top <= a.bottom + padY) {
                    size_t ra = groot(i), rb = groot(j);
                    if (ra != rb) gp[rb] = ra;
                }
            }
        }
        struct Cluster { Panel box; size_t count = 0; };
        std::vector<Cluster> clusters(n);
        for (size_t i = 0; i < n; ++i) {
            size_t r = groot(i);
            if (!clusters[r].count) clusters[r].box = glyphParts[i];
            else clusters[r].box.merge(glyphParts[i]);
            clusters[r].count++;
        }
        std::vector<Cluster> textBlocks;
        for (size_t i = 0; i < n; ++i) {
            if (gp[i] != i) continue;
            const auto &c = clusters[i];
            bool validMulti = c.count >= 2 && c.box.width() >= 36 * s &&
                              c.box.height() >= 12 * s && c.box.height() <= 600 * s &&
                              c.box.fill() >= .05;
            bool validSolid = c.count == 1 && c.box.width() >= 28 * s &&
                              c.box.height() >= 18 * s && c.box.fill() >= .55;
            bool validSingleLine = c.count == 1 && c.box.width() >= 48 * s &&
                                   c.box.height() >= 12 * s && c.box.height() <= 36 * s &&
                                   c.box.fill() >= .25;
            if (validMulti || validSolid || validSingleLine) {
                textBlocks.push_back(c);
            }
        }
        // Ignore a single compact chrome cluster if one larger text block exists.
        if (textBlocks.size() > 1) {
            std::vector<Cluster> large;
            for (const auto &c : textBlocks) {
                if (c.count == 1 && c.box.smallChrome(scale)) {
                    if (diag) diag->decorations++;
                    continue;
                }
                large.push_back(c);
            }
            if (!large.empty()) textBlocks.swap(large);
        }
        if (textBlocks.size() == 1) {
            Panel box = textBlocks[0].box;
            size_t margin = 6 * s;
            box.left = box.left > margin ? box.left - margin : 0;
            box.top = box.top > margin ? box.top - margin : 0;
            box.right = std::min(w, box.right + margin);
            box.bottom = std::min(h, box.bottom + margin);
            result = box;
            if (diag) {
                diag->isTextBlock = textBlocks[0].count >= 2 || textBlocks[0].box.fill() < .55;
                diag->panels = 1;
            }
            return true;
        }
        if (textBlocks.size() > 1) {
            if (diag) {
                diag->panels = textBlocks.size();
                diag->reject = PanelReject::MultiplePanels;
                diag->rejectW = textBlocks[1].box.width();
                diag->rejectH = textBlocks[1].box.height();
                diag->rejectPixels = textBlocks[1].box.pixels;
            }
            return false;
        }
    }

    if (candidates.empty()) return true;
    if (diag) {
        diag->panels = candidates.size();
        const auto &c = candidates.size() > 1 ? candidates[1] : candidates[0];
        diag->reject = candidates.size() > 1 ? PanelReject::MultiplePanels
                     : (c.width() < 28 * s || c.height() < 18 * s ? PanelReject::TooSmall : PanelReject::LowFill);
        diag->rejectW = c.width();
        diag->rejectH = c.height();
        diag->rejectPixels = c.pixels;
    }
    return false;
}

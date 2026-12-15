#pragma once
#import <Vision/Vision.h>
#include <algorithm>
#include <cstdint>
#include <vector>

struct OcrDiag {
    size_t scale = 0;
    size_t lines = 0;
    size_t droppedLines = 0;
    size_t chars = 0;
    float minConf = 0.0f;
    bool verified = false;
    bool fallbackUsed = false;
    bool sparseText = false;
};

static bool chooseDarkBackground(CGImageRef image, bool &isSparse) {
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    isSparse = false;
    if (!w || !h) return false;
    size_t sw = std::min<size_t>(w, 256), sh = std::min<size_t>(h, 128);
    std::vector<uint8_t> buf(sw * sh * 4, 0);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(buf.data(), sw, sh, 8, sw * 4, rgb,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    if (!ctx) return false;
    CGContextSetInterpolationQuality(ctx, kCGInterpolationNone);
    CGContextDrawImage(ctx, CGRectMake(0, 0, sw, sh), image);
    CGContextRelease(ctx);
    uint64_t lumSum = 0, opaqueCount = 0;
    uint64_t coreLumSum = 0, coreCount = 0;
    for (size_t i = 0; i < sw * sh; ++i) {
        uint8_t a = buf[i * 4 + 3];
        if (a < 80) continue;
        uint32_t r = std::min<uint32_t>(255u, buf[i * 4] * 255u / a);
        uint32_t g = std::min<uint32_t>(255u, buf[i * 4 + 1] * 255u / a);
        uint32_t b = std::min<uint32_t>(255u, buf[i * 4 + 2] * 255u / a);
        uint32_t lum = (r * 299u + g * 587u + b * 114u) / 1000u;
        lumSum += lum;
        opaqueCount++;
        if (a >= 200) {
            coreLumSum += lum;
            coreCount++;
        }
    }
    if (!opaqueCount) return false;
    double meanLum = (double)lumSum / (double)opaqueCount;
    double opaqueFrac = (double)opaqueCount / (double)(sw * sh);
    if (opaqueFrac < 0.50) {
        // Floating / translucent-glass text: measure high-alpha glyph strokes
        // rather than translucent drop shadows, and pick contrasting polarity.
        isSparse = true;
        double glyphLum = coreCount ? (double)coreLumSum / (double)coreCount : meanLum;
        return glyphLum >= 128.0;
    }
    return meanLum < 128.0;
}

// Fast Vision often assigns the same confidence to a correct line and a
// single-letter error. Read small text at a larger scale before trusting it,
// and flatten translucent cards or floating glyphs onto a contrasting opaque
// background.
static NSString *recognizeAtScale(CGImageRef image, size_t scale, bool darkBg, OcrDiag *diag = nullptr) {
    size_t w = CGImageGetWidth(image) * scale, h = CGImageGetHeight(image) * scale;
    if (scale > 1 && (w * h > 6000000 || w > 8192 || h > 8192)) return nil;
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(nullptr, w, h, 8, w * 4, rgb,
                                             kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(rgb);
    if (!ctx) return nil;
    CGContextSetRGBFillColor(ctx, darkBg ? 0.0 : 1.0, darkBg ? 0.0 : 1.0, darkBg ? 0.0 : 1.0, 1.0);
    CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), image);
    CGImageRef prepared = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    if (!prepared) return nil;

    VNRecognizeTextRequest *req = [VNRecognizeTextRequest new];
    req.recognitionLevel = VNRequestTextRecognitionLevelFast;
    req.usesLanguageCorrection = NO;
    req.minimumTextHeight = .005;
    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:prepared options:@{}];
    CGImageRelease(prepared);
    if (![handler performRequests:@[req] error:nil] || !req.results.count) return nil;

    NSMutableArray *lines = [NSMutableArray new];
    size_t dropped = 0;
    float minConf = 1.0f, maxConf = 0.0f, sumConf = 0.0f;
    for (VNRecognizedTextObservation *o in req.results) {
        VNRecognizedText *t = [o topCandidates:1].firstObject;
        if (!t.string.length || t.confidence < .30f) {
            dropped++;
            continue;
        }
        if (t.confidence < minConf) minConf = t.confidence;
        if (t.confidence > maxConf) maxConf = t.confidence;
        sumConf += t.confidence;
        [lines addObject:t.string];
    }
    if (!lines.count) return nil;
    float avgConf = sumConf / (float)lines.count;
    if (maxConf < .49f || avgConf < .45f) return nil;

    NSString *joined = [lines componentsJoinedByString:@"\n"];
    if (diag) {
        diag->scale = scale;
        diag->lines = lines.count;
        diag->droppedLines = dropped;
        diag->chars = joined.length;
        diag->minConf = minConf;
    }
    return joined;
}

static BOOL needsVerification(NSString *line) {
    return [line rangeOfString:@"\\b[bcdfghjklmnpqrstvwxz]{4,}\\b"
                        options:NSRegularExpressionSearch].location != NSNotFound;
}

// Keep literal acronyms intact. Prefer multi-scale agreement when suspicious
// lowercase consonant clusters appear, without discarding valid multi-line text.
static NSString *recognizeReply(CGImageRef image, OcrDiag *diag = nullptr) {
    if (diag) *diag = {};
    bool isSparse = false;
    bool darkBg = chooseDarkBackground(image, isSparse);
    OcrDiag primaryDiag{};
    size_t primaryScale = (isSparse && CGImageGetHeight(image) < 64) ? 4 : 2;
    NSString *primary = recognizeAtScale(image, primaryScale, darkBg, &primaryDiag);
    if (!primary.length && primaryScale > 2) primary = recognizeAtScale(image, 2, darkBg, &primaryDiag);
    if (!primary.length) primary = recognizeAtScale(image, 1, darkBg, &primaryDiag);
    if (!primary.length && isSparse) {
        darkBg = !darkBg;
        primary = recognizeAtScale(image, primaryScale, darkBg, &primaryDiag);
        if (!primary.length && primaryScale > 2) primary = recognizeAtScale(image, 2, darkBg, &primaryDiag);
        if (!primary.length) primary = recognizeAtScale(image, 1, darkBg, &primaryDiag);
    }
    if (!primary.length) return nil;
    primaryDiag.sparseText = isSparse;
    if (!needsVerification(primary)) {
        if (diag) *diag = primaryDiag;
        return primary;
    }
    OcrDiag largeDiag{};
    size_t largeScale = primaryScale >= 4 ? 8 : 4;
    NSString *large = recognizeAtScale(image, largeScale, darkBg, &largeDiag);
    largeDiag.sparseText = isSparse;
    if (!large || [primary isEqual:large]) {
        if (diag) { *diag = primaryDiag; diag->verified = true; }
        return primary;
    }
    OcrDiag checkDiag{};
    NSString *check = recognizeAtScale(image, largeScale < 8 ? 8 : 2, darkBg, &checkDiag);
    if (!check) check = recognizeAtScale(image, 1, darkBg, &checkDiag);
    checkDiag.sparseText = isSparse;
    if ([check isEqual:large]) {
        if (diag) { *diag = largeDiag; diag->verified = true; }
        return large;
    }
    if ([check isEqual:primary]) {
        if (diag) { *diag = primaryDiag; diag->verified = true; }
        return primary;
    }
    if (!needsVerification(large)) {
        if (diag) { *diag = largeDiag; diag->verified = true; diag->fallbackUsed = true; }
        return large;
    }
    if (check.length && !needsVerification(check)) {
        if (diag) { *diag = checkDiag; diag->verified = true; diag->fallbackUsed = true; }
        return check;
    }
    if (diag) { *diag = largeDiag; diag->verified = true; diag->fallbackUsed = true; }
    return large;
}

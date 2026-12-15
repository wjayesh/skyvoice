#define main overlayProgram
#import "../Sources/Overlay.mm"
#undef main
#include <cassert>

static void renderCase(CVPixelBufferRef buffer, int scale, void (^draw)(CGContextRef ctx)) {
    CVPixelBufferLockBaseAddress(buffer, 0);
    auto rgb = CGColorSpaceCreateDeviceRGB();
    auto ctx = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(buffer),
                                     CVPixelBufferGetWidth(buffer),
                                     CVPixelBufferGetHeight(buffer), 8,
                                     CVPixelBufferGetBytesPerRow(buffer), rgb,
                                     kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(rgb);
    assert(ctx);
    CGContextScaleCTM(ctx, scale, scale);
    CGContextClearRect(ctx, CGRectMake(0, 0, 1200, 600));
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:ctx flipped:NO];
    draw(ctx);
    [NSGraphicsContext restoreGraphicsState];
    CGContextRelease(ctx);
    CVPixelBufferUnlockBaseAddress(buffer, 0);
}

int main(){@autoreleasepool{
    for(int scale:{1,2}){
        int w=1200*scale,h=600*scale;
        CVPixelBufferRef buffer=nullptr;
        assert(CVPixelBufferCreate(nullptr,w,h,kCVPixelFormatType_32BGRA,nullptr,&buffer)==kCVReturnSuccess);
        NSString *value=@"The garden gate is open.";
        for(int mode=0;mode<8;++mode){
            renderCase(buffer, scale, ^(CGContextRef ctx) {
                if(mode && mode!=6){
                    [NSColor.whiteColor setFill];
                    NSRectFill(NSMakeRect(30,40,280,46));
                    [value drawAtPoint:NSMakePoint(42,52) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:18],NSForegroundColorAttributeName:NSColor.blackColor}];
                    if(mode==4)NSRectFill(NSMakeRect(700,350,4,4));
                    if(mode==2)NSRectFill(NSMakeRect(700,350,200,48));
                    if(mode==3)NSRectFill(NSMakeRect(0,0,1200,600));
                }
                if(mode>=5){
                    [NSColor.whiteColor setFill];
                    // 53 x 43 control with clipped corners, separate from the reply.
                    CGFloat y=mode==7?40:350;
                    NSRectFill(NSMakeRect(700,y+6,53,31));
                    NSRectFill(NSMakeRect(714,y,25,43));
                }
            });
            BOOL empty=NO;
            FrameDiag diag{};
            NSString *result=readBubble(buffer,empty,(size_t)scale,&diag);
            assert(empty==(mode==0||mode==6));
            if(mode==1||mode==4||mode==5||mode==7) assert([result isEqual:value]);
            else assert(result==nil);
            if(mode==2) assert(diag.panelDiag.reject==PanelReject::MultiplePanels);
            if(mode==3) assert(diag.panelDiag.reject==PanelReject::TooMuchInk);
        }

        // Regression 8: Dark rounded pill with soft drop shadow.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            NSShadow *sh=[NSShadow new];
            sh.shadowColor=[NSColor colorWithWhite:0 alpha:0.35];
            sh.shadowBlurRadius=14; sh.shadowOffset=NSMakeSize(0,-4);
            [sh set];
            [[NSColor colorWithWhite:0.12 alpha:0.92] setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(40,40,260,44) xRadius:22 yRadius:22] fill];
            [[NSShadow new] set];
            [value drawAtPoint:NSMakePoint(56,52) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:16],NSForegroundColorAttributeName:NSColor.whiteColor}];
        });
        BOOL empty=NO;
        assert([[readBubble(buffer,empty,(size_t)scale) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] isEqual:value]);
        assert(!empty);

        // Regression 9: Short reply ("Yes.") in shadowed rounded pill.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            NSShadow *sh=[NSShadow new];
            sh.shadowColor=[NSColor colorWithWhite:0 alpha:0.35];
            sh.shadowBlurRadius=12; sh.shadowOffset=NSMakeSize(0,-4);
            [sh set];
            [[NSColor colorWithWhite:0.12 alpha:0.92] setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(40,40,68,42) xRadius:21 yRadius:21] fill];
            [[NSShadow new] set];
            [@"Yes." drawAtPoint:NSMakePoint(56,51) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:16],NSForegroundColorAttributeName:NSColor.whiteColor}];
        });
        NSString *shortReply=readBubble(buffer,empty,(size_t)scale);
        assert(!empty && [shortReply localizedCaseInsensitiveContainsString:@"Yes"]);

        // Regression 10: Multi-line reply with lowercase technical words (https, json, zsh, ctrl).
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            [[NSColor colorWithWhite:0.12 alpha:0.90] setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(40,40,460,120) xRadius:16 yRadius:16] fill];
            NSArray *lines=@[@"Check https://localhost:3000 in zsh.", @"Run npm test and inspect config.json.", @"Press ctrl+c when done."];
            for(int i=0;i<3;i++)
                [lines[i] drawAtPoint:NSMakePoint(56,122-i*28) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:14],NSForegroundColorAttributeName:NSColor.whiteColor}];
        });
        NSString *multi=readBubble(buffer,empty,(size_t)scale);
        assert(!empty && multi.length>40 && [multi localizedCaseInsensitiveContainsString:@"npm test"]);

        // Regression 11: Bubble + 6x6pt dot (previously failed at 2x).
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            [NSColor.whiteColor setFill];
            NSRectFill(NSMakeRect(40,40,280,46));
            [value drawAtPoint:NSMakePoint(52,52) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:18],NSForegroundColorAttributeName:NSColor.blackColor}];
            NSRectFill(NSMakeRect(700,350,6,6));
        });
        assert([readBubble(buffer,empty,(size_t)scale) isEqual:value]);

        // Regression 12: Bubble + shadowed 53x43 floating control (previously failed at 1x).
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            [NSColor.whiteColor setFill];
            NSRectFill(NSMakeRect(40,40,280,46));
            [value drawAtPoint:NSMakePoint(52,52) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:18],NSForegroundColorAttributeName:NSColor.blackColor}];
            NSShadow *sh=[NSShadow new];
            sh.shadowColor=[NSColor colorWithWhite:0 alpha:0.35];
            sh.shadowBlurRadius=8;
            [sh set];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(700,350,53,43) xRadius:18 yRadius:18] fill];
        });
        assert([readBubble(buffer,empty,(size_t)scale) isEqual:value]);

        // Regression 13: Speech bubble with bottom pointer tail (previously failed at 1x and 2x).
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            [NSColor.whiteColor setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(40,52,260,44) xRadius:18 yRadius:18] fill];
            NSBezierPath *tail=[NSBezierPath bezierPath];
            [tail moveToPoint:NSMakePoint(160,54)];
            [tail lineToPoint:NSMakePoint(170,40)];
            [tail lineToPoint:NSMakePoint(180,54)];
            [tail closePath];
            [tail fill];
            [value drawAtPoint:NSMakePoint(56,64) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:16],NSForegroundColorAttributeName:NSColor.blackColor}];
        });
        assert([readBubble(buffer,empty,(size_t)scale) isEqual:value]);

        // Regression 14: Hollow wireframe box must still be rejected as LowFill.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            [NSColor.whiteColor setStroke];
            NSBezierPath *frame=[NSBezierPath bezierPathWithRect:NSMakeRect(40,40,280,120)];
            frame.lineWidth=4;
            [frame stroke];
        });
        FrameDiag wireDiag{};
        assert(readBubble(buffer,empty,(size_t)scale,&wireDiag)==nil && !empty);
        assert(wireDiag.panelDiag.reject==PanelReject::LowFill);

        // Regression 15: Floating white text on transparent background with subtle shadow.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            NSShadow *sh=[NSShadow new];
            sh.shadowColor=[NSColor colorWithWhite:0 alpha:0.45];
            sh.shadowBlurRadius=2.0; sh.shadowOffset=NSMakeSize(0,-1);
            [sh set];
            [value drawAtPoint:NSMakePoint(120,120) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:15 weight:NSFontWeightMedium],NSForegroundColorAttributeName:NSColor.whiteColor}];
        });
        FrameDiag floatDiag{};
        NSString *floatRes=readBubble(buffer,empty,(size_t)scale,&floatDiag);
        assert(!empty && floatDiag.panelDiag.isTextBlock && [floatRes isEqual:value]);

        // Regression 16: Ultra-thin glass card (alpha=0.06 <= 20/255) with white text.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            [[NSColor colorWithWhite:0.12 alpha:0.06] setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(100,100,320,56) xRadius:16 yRadius:16] fill];
            NSShadow *sh=[NSShadow new];
            sh.shadowColor=[NSColor colorWithWhite:0 alpha:0.45];
            sh.shadowBlurRadius=2.0; sh.shadowOffset=NSMakeSize(0,-1);
            [sh set];
            [value drawAtPoint:NSMakePoint(116,120) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:15 weight:NSFontWeightMedium],NSForegroundColorAttributeName:NSColor.whiteColor}];
        });
        assert([readBubble(buffer,empty,(size_t)scale) isEqual:value]);

        // Regression 17: Multi-line floating dark text on transparent background.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            NSArray *lines=@[@"The build finished cleanly.", @"All regression tests passed."];
            for(int i=0;i<2;i++)
                [lines[i] drawAtPoint:NSMakePoint(120,160-i*24) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:16 weight:NSFontWeightMedium],NSForegroundColorAttributeName:NSColor.blackColor}];
        });
        NSString *darkFloat=readBubble(buffer,empty,(size_t)scale);
        assert(!empty && [darkFloat localizedCaseInsensitiveContainsString:@"cleanly"] && [darkFloat localizedCaseInsensitiveContainsString:@"regression tests"]);

        // Regression 18: Floating text + distant 53x43 idle control.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            [NSColor.whiteColor setFill];
            NSRectFill(NSMakeRect(700,356,53,31));
            NSRectFill(NSMakeRect(714,350,25,43));
            NSShadow *sh=[NSShadow new];
            sh.shadowColor=[NSColor colorWithWhite:0 alpha:0.45];
            sh.shadowBlurRadius=2.0; sh.shadowOffset=NSMakeSize(0,-1);
            [sh set];
            [value drawAtPoint:NSMakePoint(120,120) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:15 weight:NSFontWeightMedium],NSForegroundColorAttributeName:NSColor.whiteColor}];
        });
        assert([readBubble(buffer,empty,(size_t)scale) isEqual:value]);

        // Regression 19: Two separate floating text labels far apart must be rejected.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            [@"First label here." drawAtPoint:NSMakePoint(60,60) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:16],NSForegroundColorAttributeName:NSColor.whiteColor}];
            [@"Second label there." drawAtPoint:NSMakePoint(700,360) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:16],NSForegroundColorAttributeName:NSColor.whiteColor}];
        });
        FrameDiag twoFloat{};
        assert(readBubble(buffer,empty,(size_t)scale,&twoFloat)==nil && !empty);
        assert(twoFloat.panelDiag.reject==PanelReject::MultiplePanels);

        // Regression 20: Single 18x18 animation/spinner dot must be rejected.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            [NSColor.whiteColor setFill];
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(300,300,18,18)] fill];
        });
        assert(readBubble(buffer,empty,(size_t)scale)==nil);

        // Regression 21: Short 2-word floating reply with heavy drop shadow.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            NSShadow *sh=[NSShadow new];
            sh.shadowColor=[NSColor colorWithWhite:0 alpha:0.65];
            sh.shadowBlurRadius=3.5; sh.shadowOffset=NSMakeSize(0,-1);
            [sh set];
            [@"All set." drawAtPoint:NSMakePoint(120,120) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:16 weight:NSFontWeightMedium],NSForegroundColorAttributeName:NSColor.whiteColor}];
        });
        NSString *twoWord=readBubble(buffer,empty,(size_t)scale);
        assert(!empty && [twoWord localizedCaseInsensitiveContainsString:@"All set"]);

        // Regression 22: Two-line floating reply where each line merges into a wide strip.
        renderCase(buffer, scale, ^(CGContextRef ctx) {
            NSShadow *sh=[NSShadow new];
            sh.shadowColor=[NSColor colorWithWhite:0 alpha:0.75];
            sh.shadowBlurRadius=4.0; sh.shadowOffset=NSMakeSize(0,-1);
            [sh set];
            NSArray *lines=@[@"The meeting starts at three.", @"Your notes are ready now."];
            for(int i=0;i<2;i++)
                [lines[i] drawAtPoint:NSMakePoint(120,160-i*26) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:16 weight:NSFontWeightMedium],NSForegroundColorAttributeName:NSColor.whiteColor}];
        });
        NSString *twoLine=readBubble(buffer,empty,(size_t)scale);
        assert(!empty && [twoLine localizedCaseInsensitiveContainsString:@"meeting"] && [twoLine localizedCaseInsensitiveContainsString:@"notes"]);

        CVPixelBufferRelease(buffer);
    }
    puts("Synthetic overlay recognition passed");
}}

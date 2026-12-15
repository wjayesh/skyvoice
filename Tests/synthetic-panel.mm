#import <Cocoa/Cocoa.h>
#import <Vision/Vision.h>
#include <vector>
#include <algorithm>
double now(){return NSProcessInfo.processInfo.systemUptime;}
int main(){@autoreleasepool{
    for(int scale:{1,2}){
        int w=512*scale,h=140*scale;
        auto color=CGColorSpaceCreateDeviceRGB();
        auto ctx=CGBitmapContextCreate(nullptr,w,h,8,4*w,color,kCGImageAlphaPremultipliedLast);
        CGColorSpaceRelease(color);
        CGContextScaleCTM(ctx,scale,scale);
        NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:ctx flipped:NO];
        [NSColor.whiteColor setFill];NSRectFill(NSMakeRect(0,0,512,140));
        NSArray *lines=@[@"Your next meeting starts in twenty minutes.",@"The notes are ready.",@"You have time for a coffee."];
        for (int i=0;i<3;i++) [lines[i] drawAtPoint:NSMakePoint(18,98-32*i) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:18],NSForegroundColorAttributeName:NSColor.blackColor}];
        CGImageRef img=CGBitmapContextCreateImage(ctx);
        for(auto quality:{VNRequestTextRecognitionLevelFast}){
            std::vector<double> elapsed;
            int exact=0;
            for(int n=0;n<31;n++){@autoreleasepool{
                double t=now();
                VNRecognizeTextRequest *r=[VNRecognizeTextRequest new];
                r.recognitionLanguages=@[@"en-US"];r.recognitionLevel=quality;r.usesLanguageCorrection=NO;
                VNImageRequestHandler *handler=[[VNImageRequestHandler alloc] initWithCGImage:img options:@{}];
                NSError *e=nil;
                if(![handler performRequests:@[r] error:&e]){NSLog(@"%@",e);return 1;}
                NSMutableArray *values=[NSMutableArray array];
                for(VNRecognizedTextObservation *o in r.results) [values addObject:[o topCandidates:1].firstObject.string];
                double ms=(now()-t)*1000;
                if(!n){printf("%dx%d %s first %.1fms ",w,h,quality==VNRequestTextRecognitionLevelFast?"fast":"accurate",ms);fflush(stdout);}
                else {elapsed.push_back(ms);exact+=[values isEqualToArray:lines];}
            }}
            std::sort(elapsed.begin(),elapsed.end());
            printf("median %.1fms p95 %.1fms exact %d/30\n",(elapsed[14]+elapsed[15])/2,elapsed[28],exact);fflush(stdout);
        }
        CGImageRelease(img);CGContextRelease(ctx);
    }
}}

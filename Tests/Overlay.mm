#import <Cocoa/Cocoa.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <Vision/Vision.h>
#include <vector>
static void inspect(CGImageRef image) {
    size_t w=CGImageGetWidth(image), h=CGImageGetHeight(image);
    std::vector<unsigned char> pixels(w*h*4);
    CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(pixels.data(),w,h,8,w*4,rgb,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    if(!ctx)return;
    CGContextDrawImage(ctx,CGRectMake(0,0,w,h),image);
    size_t x0=w,y0=h,x1=0,y1=0,n=0;
    for(size_t y=0;y<h;y++)for(size_t x=0;x<w;x++)if(pixels[4*(y*w+x)+3]>20){
        x0=MIN(x,x0);y0=MIN(y,y0);x1=MAX(x,x1);y1=MAX(y,y1);n++;
    }
    fprintf(stderr,"overlay %zux%zu ink=%zu ",w,h,n);
    if(n>50 && n<w*h/2){
        fprintf(stderr,"bounds=%zux%zu ",x1-x0+1,y1-y0+1);
        for(int bg:{0,255}){
            for(size_t i=0;i<w*h;i++){
                if(bg)for(int j=0;j<3;j++)pixels[i*4+j]+=255-pixels[i*4+3];
                pixels[i*4+3]=255;
            }
            CGImageRef flat=CGBitmapContextCreateImage(ctx);
            VNRecognizeTextRequest *req=[VNRecognizeTextRequest new];
            req.recognitionLevel=VNRequestTextRecognitionLevelFast;
            req.usesLanguageCorrection=NO;
            req.minimumTextHeight=.005;
            VNImageRequestHandler *handler=[[VNImageRequestHandler alloc]initWithCGImage:flat options:@{}];
            if([handler performRequests:@[req] error:nil]){
                bool known=false;float confidence=0;
                for(VNRecognizedTextObservation *o in req.results){
                    VNRecognizedText *t=[o topCandidates:1].firstObject;
                    if([t.string localizedCaseInsensitiveContainsString:@"blue door"]){
                        known=true;confidence=t.confidence;
                    }
                }
                fprintf(stderr,"lines=%lu known=%d conf=%.2f ",(unsigned long)req.results.count,known,confidence);
            }
            CGImageRelease(flat);
        }
    }
    fprintf(stderr,"\n");CGContextRelease(ctx);
}
static void sample(){
    auto app=[NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.openai.sky.dive"].firstObject;
    if(!app)return;
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content,NSError *err){
        if(err){fprintf(stderr,"permission or content error %ld\n",(long)err.code);return;}
        for(SCWindow *w in content.windows){
            if(w.owningApplication.processID!=app.processIdentifier||w.windowLayer!=102||w.frame.size.width<600||w.frame.size.height<400||w.title.length)continue;
            SCContentFilter *filter=[[SCContentFilter alloc]initWithDesktopIndependentWindow:w];
            SCStreamConfiguration *config=[SCStreamConfiguration new];
            config.width=w.frame.size.width*filter.pointPixelScale;
            config.height=w.frame.size.height*filter.pointPixelScale;
            config.showsCursor=NO;config.ignoreShadowsSingleWindow=YES;
            config.backgroundColor=NSColor.clearColor.CGColor;
            [SCScreenshotManager captureImageWithFilter:filter configuration:config completionHandler:^(CGImageRef image,NSError *error){
                if(image) inspect(image);
                else fprintf(stderr,"capture error %ld\n",(long)error.code);
            }];
        }
    }];
}
int main(){@autoreleasepool{
    [NSApplication sharedApplication];
    if(!CGPreflightScreenCaptureAccess()&&!CGRequestScreenCaptureAccess()){fprintf(stderr,"awaiting permission\n");return 1;}
    fprintf(stderr,"authorized\n");
    for(int i=0;i<4;i++){sample(); [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];}
}}

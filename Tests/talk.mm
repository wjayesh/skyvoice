#import <Cocoa/Cocoa.h>
#import "../Sources/Recognition.h"
#include <cassert>
#include <cstdio>
int main(){@autoreleasepool{
 assert(needsVerification(@"we can tslk more naturally now."));
 assert(!needsVerification(@"TSLK HTTP HTML JSON and XML."));
 assert(!needsVerification(@"we can talk more naturally now."));
 int wrong=0,total=0;
 for(int fs=12;fs<=22;fs++) for(float pos:{0.f,.5f})for(double weight:{0.,.23,.3}) for(int dark:{0,1}){@autoreleasepool{
  int w=560,h=52;
  auto rgb=CGColorSpaceCreateDeviceRGB();
  auto ctx=CGBitmapContextCreate(0,w,h,8,4*w,rgb,kCGImageAlphaPremultipliedLast);
  [NSGraphicsContext saveGraphicsState];
  NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:ctx flipped:NO];
  [(dark?NSColor.blackColor:NSColor.whiteColor) setFill];NSRectFill(NSMakeRect(0,0,w,h));
  NSString *s=@"we can talk more naturally now.";
  [s drawAtPoint:NSMakePoint(10+pos,10+pos) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:fs weight:weight],NSForegroundColorAttributeName:dark?NSColor.whiteColor:NSColor.blackColor}];
  CGImageRef img=CGBitmapContextCreateImage(ctx);
  NSString *answer=recognizeReply(img);
  if(!answer || ![answer localizedCaseInsensitiveContainsString:@" talk "]) ++wrong;
  total++;
  [NSGraphicsContext restoreGraphicsState];
  CGImageRelease(img);CGContextRelease(ctx);CGColorSpaceRelease(rgb);
 }}
 printf("talk recognized in %d/%d cases\n",total-wrong,total);return wrong?1:0;
}}

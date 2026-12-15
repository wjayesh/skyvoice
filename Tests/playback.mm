// Exercise Foundation temp paths and the real sandbox, stopping before audio output.
#import "../Sources/Playback.mm"
#import "Match.h"
int main() {
    @autoreleasepool {
        if (!matchesExample(example) || !matchesExample(@" the blue door is open\n") ||
            matchesExample(@"The blue door is open. More") || matchesExample(@"") ||
            matchesExample(@"Reply only with The blue door is open.")) return 2;
        signal(SIGPIPE,SIG_IGN);
        NS_VALID_UNTIL_END_OF_SCOPE Playback *player = [Playback new];
        __block int checks = 0;
        __block BOOL decoded = NO;
        player.safe = ^BOOL{ return ++checks < 3; };
        player.status = ^(NSString *status){
            if ([status isEqual:@"Preparing voice…"]) return;
            decoded = checks == 3 && [status isEqual:@"Playback stopped"];
            CFRunLoopStop(CFRunLoopGetMain());
        };
        [player speak:@"The blue door is open." voice:@"Heart"];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode,32,false);
        [player stop];
        return decoded ? 0 : 1;
    }
}

#import <Cocoa/Cocoa.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreAudio/CoreAudio.h>
#import <signal.h>

static NSData *readBytes(NSFileHandle *file, NSUInteger count) {
    NSMutableData *data = [NSMutableData dataWithCapacity:count];
    while (data.length < count) {
        NSData *part = [file readDataUpToLength:count-data.length error:nil];
        if (!part.length) return nil;
        [data appendData:part];
    }
    return data;
}

@interface Playback : NSObject <AVAudioPlayerDelegate>
@property(nonatomic,copy) void (^status)(NSString *);
@property(nonatomic,copy) BOOL (^safe)(void);
- (void)stop;
- (void)prepare;
- (void)speak:(NSString *)text voice:(NSString *)voice;
@end

@implementation Playback {
    NSTask *_task;
    NSFileHandle *_input, *_output;
    AVAudioPlayer *_player;
    NSUInteger _generation;
    NSTimer *_timeout;
    BOOL _busy;
}
- (void)stop {
    ++_generation;
    _busy = NO;
    [_timeout invalidate];
    _player.delegate = nil;
    [_player stop];
    _player = nil;
    [_input closeAndReturnError:nil];
    if (_task.running) [_task terminate];
    _task = nil;
    _input = _output = nil;
}
- (void)finish:(NSString *)message {
    [self stop];
    self.status(message);
}
- (void)next:(NSData *)request {
    if (!self.safe()) return [self finish:@"Playback stopped"];
    NSUInteger generation = _generation;
    NSFileHandle *input = _input, *output = _output;
    _timeout = [NSTimer scheduledTimerWithTimeInterval:30 repeats:NO block:^(NSTimer *timer) {
        if (generation == self->_generation) [self finish:@"Voice timed out"];
    }];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        @autoreleasepool {
            NSData *header = [input writeData:request error:nil] ? readBytes(output,4) : nil;
            uint32_t length = header ? CFSwapInt32BigToHost(*(const uint32_t *)header.bytes) : 0;
            NSData *audio = length && length<=16000000 ? readBytes(output,length) : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (generation != self->_generation) return;
                [self->_timeout invalidate];
                if (header && !length) {
                    self->_busy = NO;
                    self->_player.delegate = nil;
                    self->_player = nil;
                    self.status(@"Ready");
                    return;
                }
                if (!audio) return [self finish:@"Local voice failed"];
                if (!self.safe()) return [self finish:@"Playback stopped"];
                self->_player = [[AVAudioPlayer alloc] initWithData:audio error:nil];
                self->_player.delegate = self;
                if (![self->_player play]) return [self finish:@"Audio unavailable"];
                self.status(@"Speaking");
            });
        }
    });
}
- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)success {
    if (player != _player) return;
    if (!success) return [self finish:@"Audio interrupted"];
    [self next:[@"+\n" dataUsingEncoding:NSUTF8StringEncoding]];
}
- (void)speak:(NSString *)text voice:(NSString *)voice {
    if (_busy) [self stop];
    if (!text.length || !self.safe()) return [self finish:@"Playback stopped"];
    NSMutableData *request = [[NSJSONSerialization dataWithJSONObject:@{@"text":text,@"voice":voice}
                                                    options:0 error:nil] mutableCopy];
    if (!request || request.length>1048575) return [self finish:@"Reply unavailable"];
    [request appendBytes:"\n" length:1];
    [self prepare];
    if (!_task) return;
    _busy = YES;
    self.status(@"Preparing voice…");
    [self next:request];
}
- (void)prepare {
    if (_task.running || _busy) return;
    if (_task) [self stop];
    NSString *root = NSBundle.mainBundle.resourcePath;
    NSString *temp = [NSTemporaryDirectory().stringByResolvingSymlinksInPath stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSFileManager *files = NSFileManager.defaultManager;
    if (![files createDirectoryAtPath:temp withIntermediateDirectories:NO attributes:@{NSFilePosixPermissions:@0700} error:nil])
        return [self finish:@"Voice setup unavailable"];
    // Foundation can shorten /private/var to /var. Seatbelt matches the physical path.
    char physical[PATH_MAX];
    if (!realpath(temp.fileSystemRepresentation,physical)) {
        [files removeItemAtPath:temp error:nil];
        return [self finish:@"Voice setup unavailable"];
    }
    temp = [files stringWithFileSystemRepresentation:physical length:strlen(physical)];
    _task = [NSTask new];
    _task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/sandbox-exec"];
    _task.environment = @{@"HOME":temp,@"TMPDIR":temp,@"PATH":@"/usr/bin:/bin"};
    _task.arguments = @[@"-D",[@"SCRATCH=" stringByAppendingString:temp],@"-f",
                        [root stringByAppendingPathComponent:@"worker.sb"],
                        @"/opt/homebrew/opt/python@3.12/bin/python3.12",@"-IB",
                        [root stringByAppendingPathComponent:@"speak.py"], @"--session"];
    NSPipe *inPipe = NSPipe.pipe, *outPipe = NSPipe.pipe;
    _input = inPipe.fileHandleForWriting;
    _output = outPipe.fileHandleForReading;
    _task.standardInput = inPipe;
    _task.standardOutput = outPipe;
    _task.standardError = NSFileHandle.fileHandleWithNullDevice;
    _task.terminationHandler = ^(NSTask *task) { [files removeItemAtPath:temp error:nil]; };
    if (![_task launchAndReturnError:nil]) {
        [files removeItemAtPath:temp error:nil];
        return [self finish:@"Cannot launch local voice"];
    }
}
@end

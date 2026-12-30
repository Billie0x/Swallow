#import "GPSound.h"
#import <AudioToolbox/AudioToolbox.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <mach-o/getsect.h>
#import <mach-o/loader.h>
#import "GPPrefs.h"

// System sounds can only be loaded from a file, so the one in the binary is written out once.
static SystemSoundID load(int sound) {
    static SystemSoundID ids[GP_SOUNDS];
    if (ids[sound]) return ids[sound];
    Dl_info info;
    if (!dladdr((const void *)&GPPlay, &info)) return 0;
    char section[17];
    snprintf(section, sizeof section, "sound_%d", sound);
    unsigned long size = 0;
    uint8_t *bytes = getsectiondata((const struct mach_header_64 *)info.dli_fbase, "__TEXT", section, &size);
    if (!bytes) return 0;
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"swallow-%d.wav", sound]];
    if (![[NSData dataWithBytes:bytes length:size] writeToFile:path atomically:YES]) return 0;
    AudioServicesCreateSystemSoundID((__bridge CFURLRef)[NSURL fileURLWithPath:path], &ids[sound]);
    return ids[sound];
}

void GPPlay(int sound) {
    static CFTimeInterval last;
    CFTimeInterval now = CACurrentMediaTime();
    if (!GPPrefs.shared.sounds || sound < 0 || sound >= GP_SOUNDS || now - last < 0.12) return; // many at once are only noise
    last = now;
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("com.swallow.sound", DISPATCH_QUEUE_SERIAL); });
    dispatch_async(queue, ^{ // the first one takes a while, which the animation would wait for
        SystemSoundID loaded = load(sound);
        if (loaded) AudioServicesPlaySystemSound(loaded);
        dispatch_async(dispatch_get_main_queue(), ^{ GPNote(CFSTR("sound"), [NSString stringWithFormat:@"%d %@", sound, loaded ? @"played" : @"missing"]); });
    });
}

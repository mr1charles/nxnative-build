#import <AVFoundation/AVFoundation.h>
// Keeps the last seconds of video and sound in memory as one-second pieces of an MP4.
@interface ClipBuffer : NSObject
@property (nonatomic, readonly) double seconds;   // how much is kept right now
@property (nonatomic, readonly) NSUInteger bytes;
- (void)video:(CMSampleBufferRef)s;
- (void)audio:(CMSampleBufferRef)s;
- (void)reset;
- (void)save:(NSURL *)to done:(void (^)(NSError *error))done;   // the last CLIP_SECONDS
@end
#define CLIP_SECONDS 30

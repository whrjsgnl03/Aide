#import "ObjCCatch.h"
NSString * _Nullable AideTryObjC(void (NS_NOESCAPE ^block)(void)) {
    @try { block(); return nil; }
    @catch (NSException *e) { return [NSString stringWithFormat:@"%@: %@", e.name, e.reason ?: @""]; }
}

#import <objc/objc-exception.h>
static NSString *aideExcPath;
static objc_exception_preprocessor aidePrevPre;
static id aideExcPre(id exc) {
    @autoreleasepool {
        if ([exc isKindOfClass:[NSException class]] && aideExcPath) {
            NSException *e = exc;
            NSString *line = [NSString stringWithFormat:@"%@ [%@] %@: %@\n%@\n---\n", [NSDate date],
                              [NSThread isMainThread] ? @"main" : @"bg", e.name, e.reason ?: @"",
                              [[NSThread callStackSymbols] componentsJoinedByString:@"\n"]];
            NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:aideExcPath];
            if (!h) { [[NSFileManager defaultManager] createFileAtPath:aideExcPath contents:nil attributes:nil]; h = [NSFileHandle fileHandleForWritingAtPath:aideExcPath]; }
            [h seekToEndOfFile]; [h writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [h closeFile];
        }
    }
    return aidePrevPre ? aidePrevPre(exc) : exc;
}
void AideLogThrownExceptions(NSString *path) {
    aideExcPath = [path copy];
    aidePrevPre = objc_setExceptionPreprocessor(aideExcPre);
}

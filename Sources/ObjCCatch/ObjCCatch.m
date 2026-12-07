#import "ObjCCatch.h"
NSString * _Nullable AideTryObjC(void (NS_NOESCAPE ^block)(void)) {
    @try { block(); return nil; }
    @catch (NSException *e) { return [NSString stringWithFormat:@"%@: %@", e.name, e.reason ?: @""]; }
}

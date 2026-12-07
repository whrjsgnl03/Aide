#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Swift 가 못 잡는 Objective-C 예외(NSException)를 잡는다. 예외가 나면 그 이유를, 아니면 nil.
/// 예: 마이크가 바뀌는 순간 AVAudioNode.installTap 이 형식 불일치로 예외를 던져 앱이 죽던 문제.
NSString * _Nullable AideTryObjC(void (NS_NOESCAPE ^block)(void));
NS_ASSUME_NONNULL_END

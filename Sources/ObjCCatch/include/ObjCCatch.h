#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Swift 가 못 잡는 Objective-C 예외(NSException)를 잡는다. 예외가 나면 그 이유를, 아니면 nil.
/// 예: 마이크가 바뀌는 순간 AVAudioNode.installTap 이 형식 불일치로 예외를 던져 앱이 죽던 문제.
NSString * _Nullable AideTryObjC(void (NS_NOESCAPE ^block)(void));
/// 진단용: 던져지는 모든 ObjC 예외(잡혀서 삼켜지는 것 포함)를 파일에 이름·이유·호출 스택과 함께 적는다.
void AideLogThrownExceptions(NSString *path);
NS_ASSUME_NONNULL_END

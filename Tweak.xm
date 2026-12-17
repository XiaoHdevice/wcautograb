#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

#define LOG_PATH @"/var/mobile/Library/Logs/WCAutoGrab.log"

static BOOL kAutoGrab = YES;
static BOOL kAutoConfirm = YES;
static BOOL gBusy = NO;

static void wlog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[WCAutoGrab] %@", s);
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:@"/var/mobile/Library/Logs" withIntermediateDirectories:YES attributes:nil error:nil];
    if (![fm fileExistsAtPath:LOG_PATH]) [fm createFileAtPath:LOG_PATH contents:nil attributes:nil];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:LOG_PATH];
    [fh seekToEndOfFile];
    [fh writeData:[[s stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
    [fh closeFile];
}

// 真实包里的任务类名：WCRefineRedEnvelopTaskManager / WCRefineReceiveRedEnvelopOperation
static BOOL classContains(NSString *cn, NSArray<NSString *> *keys) {
    for (NSString *k in keys) { if ([cn containsString:k]) return YES; }
    return NO;
}

// 在视图树里点目标按钮：红包「开」「领取」、收款「确认收款」
static BOOL clickTargetButton(UIView *v) {
    if ([v isKindOfClass:[UIButton class]]) {
        UIButton *btn = (UIButton *)v;
        NSString *t = [[btn titleForState:UIControlStateNormal]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        BOOL grab = kAutoGrab && ([t isEqualToString:@"开"] || [t isEqualToString:@"领取"]);
        BOOL collect = kAutoConfirm && ([t isEqualToString:@"确认收款"] || [t isEqualToString:@"确认收钱"]);
        if (grab || collect) { wlog(@"CLICK %@", t); [btn sendActionsForControlEvents:UIControlEventTouchUpInside]; return YES; }
    }
    for (UIView *s in v.subviews) { if (clickTargetButton(s)) return YES; }
    return NO;
}

static void tryAutoOpen(id vc) {
    if (gBusy) return;
    gBusy = YES;
    if ([vc isKindOfClass:[UIViewController class]]) clickTargetButton(((UIViewController *)vc).view);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ gBusy = NO; });
}

// 红包/转账消息到达：消息体解析出 session + 类型后触发自动打开
%hook CMessageMgr
- (void)AsyncOnAddMsg:(id)msg MsgWrap:(id)wrap {
    %orig;
    NSString *desc = @"";
    @try { desc = [wrap description] ?: @""; } @catch (id e) {}
    if ([desc containsString:@"wxpay://c2cbizmessagehandler/hongbao"] ||
        [desc rangeOfString:@"红包"].location != NSNotFound ||
        [desc rangeOfString:@"转账"].location != NSNotFound) {
        wlog(@"MSG %@", desc);
        if (kAutoGrab) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (kAutoGrab) {
                    UIWindow *win = nil;
                    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                        if (sc.activationState == UISceneActivationStateForegroundActive && [sc isKindOfClass:[UIWindowScene class]]) {
                            for (UIWindow *w in ((UIWindowScene *)sc).windows) { if (w.isKeyWindow) { win = w; break; } }
                        }
                        if (win) break;
                    }
                    UIViewController *top = win.rootViewController;
                    wlog(@"MSG_HIT top=%@", top ? NSStringFromClass([top class]) : @"nil");
                }
            });
        }
    }
}
%end

// 红包详情/收款界面出现时自动点按钮
%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    NSString *cn = NSStringFromClass([self class]);
    NSArray<NSString *> *hints = @[@"WCRedEnvelopesRedEnvelopesDetailViewController",
                                   @"WCPayTransferMoneyViewController",
                                   @"WCRedEnvelope", @"Hongbao", @"Transfer", @"Receipt"];
    if (!classContains(cn, hints)) return;
    wlog(@"APPEAR %@", cn);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        tryAutoOpen(self);
    });
}
%end

%ctor {
    wlog(@"loaded");
}
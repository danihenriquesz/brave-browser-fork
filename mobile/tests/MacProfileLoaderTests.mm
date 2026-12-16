// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#import <Foundation/Foundation.h>
#include <cstdlib>
#include <map>
#include <string>
#include <utility>

struct FakeProfile { std::string name; };

class ScopedProfileKeepAliveIOS {
 public:
  explicit ScopedProfileKeepAliveIOS(FakeProfile* profile) : profile_(profile) {}
  FakeProfile* profile() { return profile_; }
 private:
  FakeProfile* profile_;
};

namespace base {
std::string SysNSStringToUTF8(NSString* value) { return value.UTF8String; }
template <typename T> T BindOnce(T block) { return block; }
}  // namespace base

namespace prefs { constexpr char kLastUsedProfile[] = "last-used-profile"; }

struct TestCheck {
  bool success;
  ~TestCheck() { if (!success) std::abort(); }
  template <typename T> TestCheck& operator<<(const T&) { return *this; }
};
#define CHECK(condition) TestCheck{static_cast<bool>(condition)}

class FakeProfileManager {
 public:
  bool fail_next = false;
  bool CreateProfileAsync(std::string name, void (^callback)(ScopedProfileKeepAliveIOS)) {
    if (fail_next) {
      fail_next = false;
      callback(ScopedProfileKeepAliveIOS(nullptr));
      return false;
    }
    auto result = profiles_.try_emplace(name, FakeProfile{name});
    callback(ScopedProfileKeepAliveIOS(&result.first->second));
    return true;
  }
 private:
  std::map<std::string, FakeProfile> profiles_;
};

class FakeLocalState {
 public:
  std::string selected;
  void SetString(const char*, const std::string& value) { selected = value; }
};

class BraveApplicationContextImpl {
 public:
  FakeProfileManager* GetProfileManager() { return &manager; }
  FakeLocalState* GetLocalState() { return &state; }
  void StartBraveServices() { ++starts; }
  FakeProfileManager manager;
  FakeLocalState state;
  int starts = 0;
};

static BraveApplicationContextImpl application;
BraveApplicationContextImpl* GetApplicationContext() { return &application; }
static int controllerCreations = 0;

@interface BraveProfileController : NSObject
@property(nonatomic, copy) NSString* name;
- (instancetype)initWithProfileKeepAlive:(ScopedProfileKeepAliveIOS)keepAlive;
@end

@implementation BraveProfileController
- (instancetype)initWithProfileKeepAlive:(ScopedProfileKeepAliveIOS)keepAlive {
  if ((self = [super init])) {
    self.name = [NSString stringWithUTF8String:keepAlive.profile()->name.c_str()];
    ++controllerCreations;
  }
  return self;
}
@end

@interface BraveCoreMain : NSObject {
 @public
  bool _braveServicesStarted;
}
@property(nonatomic, strong) BraveProfileController* profileController;
@property(nonatomic, strong) NSMutableDictionary<NSString*, BraveProfileController*>* mobileProfileControllers;
- (void)loadProfileWithIdentifier:(NSUUID*)identifier
                completionHandler:(void (^)(BraveProfileController*))completionHandler;
- (void)profileLoaded:(ScopedProfileKeepAliveIOS)keepAlive
           profileKey:(NSString*)profileKey
    completionHandler:(void (^)(BraveProfileController*))completionHandler;
- (void)prepareMobileProfileWithIdentifier:(NSUUID*)identifier
                         completionHandler:(void (^)(BraveProfileController*))completionHandler;
- (BOOL)activatePreparedMobileProfileWithIdentifier:(NSUUID*)identifier;
- (BOOL)releasePreparedMobileProfileWithIdentifier:(NSUUID*)identifier;
@end

@implementation BraveCoreMain
- (instancetype)init {
  if ((self = [super init])) {
    self.mobileProfileControllers = [NSMutableDictionary dictionary];
    _braveServicesStarted = false;
  }
  return self;
}
// PROFILE_LOADER_METHODS
@end

static void require(BOOL condition, const char* message) {
  if (!condition) { NSLog(@"%s", message); std::abort(); }
}

int main() {
  @autoreleasepool {
    BraveCoreMain* core = [[BraveCoreMain alloc] init];
    __block BraveProfileController* personal = nil;
    [core loadProfileWithIdentifier:nil completionHandler:^(BraveProfileController* profile) {
      personal = profile;
    }];
    require(personal != nil && core.profileController == personal, "Initial profile did not load");
    require(application.state.selected == "Default" && application.starts == 1, "Initial state is wrong");

    NSUUID* workID = [NSUUID UUID];
    __block BraveProfileController* work = nil;
    [core prepareMobileProfileWithIdentifier:workID completionHandler:^(BraveProfileController* profile) {
      work = profile;
    }];
    require(work != nil && core.profileController == personal, "Preparation changed the active profile");
    require(application.state.selected == "Default" && application.starts == 1, "Preparation changed global state");
    int created = controllerCreations;
    [core prepareMobileProfileWithIdentifier:workID completionHandler:^(BraveProfileController* profile) {
      require(profile == work, "Preparation did not reuse the loaded profile");
    }];
    require(controllerCreations == created, "A profile controller was created twice");
    require(![core activatePreparedMobileProfileWithIdentifier:[NSUUID UUID]], "An unprepared profile was activated");
    require([core activatePreparedMobileProfileWithIdentifier:workID], "Prepared profile did not activate");
    require(core.profileController == work && application.starts == 1, "Activation changed the wrong state");
    require(application.state.selected == std::string(workID.UUIDString.lowercaseString.UTF8String), "Last profile was not updated");
    require(![core releasePreparedMobileProfileWithIdentifier:workID], "Active profile was released");
    require([core releasePreparedMobileProfileWithIdentifier:nil], "Inactive profile was not released");

    application.manager.fail_next = true;
    __block BOOL failed = NO;
    [core prepareMobileProfileWithIdentifier:[NSUUID UUID] completionHandler:^(BraveProfileController* profile) {
      failed = profile == nil;
    }];
    require(failed && core.profileController == work, "Failed preparation changed the active profile");
    NSLog(@"Profile preparation, activation and failure isolation passed");
  }
}

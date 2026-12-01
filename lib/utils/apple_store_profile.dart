/// Build-time profile for binaries intended for Apple's public App Stores.
///
/// This is deliberately explicit: developer and non-Apple distribution builds
/// retain the full feature set, while store archives fail closed.
const bool appleStoreRestricted = bool.fromEnvironment('APPLE_STORE_RESTRICTED', defaultValue: false);

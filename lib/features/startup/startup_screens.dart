/// Startup: native splash (icon mark on #17130F) → brand intro (first cold
/// start of the day, see [introPolicy]) or a ≤250 ms fade → Home, which is
/// already loading underneath. No onboarding.
library;

export 'app_chrome.dart' show AppChrome;
export 'intro_policy.dart'
    show IntroPolicy, IntroFrequency, IntroLaunch, IntroLog, introPolicy;
export 'startup_intro.dart'
    show
        StartupIntroHost,
        StartupQuickReveal,
        kSplashOverlayStyle,
        StartupIntro,
        IntroTimeline,
        IntroGeometry,
        IntroAssets;
export 'version_gate.dart'
    show
        VersionUpdateGate,
        VersionGateConfig,
        versionGateConfig,
        compareSemver,
        isUpdateRequired;

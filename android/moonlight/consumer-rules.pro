# The optional engine adapter is loaded by name by the host. Keep its public
# wire surface while allowing R8 to optimize method bodies and the engine graph.
-keep,allowoptimization class org.snapetech.plezyng.games.EmbeddedGameStream { public static *; }
-keep,allowoptimization class org.snapetech.plezyng.games.MoonlightStreamView { public *; }

# callbacks.c resolves MoonBridge and its bridge* methods by name, while the
# other entry points use JNI symbol lookup. All callback descriptors contain
# only primitives, primitive arrays and java.lang.String, so no engine-wide
# class/member retention is needed.
-keep,allowoptimization class com.limelight.nvstream.jni.MoonBridge {
    public static native <methods>;
    public static *** bridge*(...);
}

# The stream surface is inflated by Android from activity_game.xml.
-keep,allowoptimization class com.limelight.ui.StreamView {
    public <init>(android.content.Context, android.util.AttributeSet);
}

# This class is absent from normal non-root builds; preserve its reflective
# constructor if a future supported source set supplies the optional provider.
-keep,allowoptimization class com.limelight.binding.input.evdev.EvdevCaptureProvider {
    public <init>(...);
}

# prepare_moonlight.py selects platform RSA/X.509/SHA256withRSA services instead
# of constructing a reflective BouncyCastleProvider. The remaining lightweight
# AES, ASN.1 and PEM code is reached directly and needs no package-wide keeps.
-dontwarn javax.naming.**
-dontwarn javax.jmdns.impl.DNSCache
-dontwarn org.slf4j.**
-dontwarn org.codehaus.mojo.animal_sniffer.IgnoreJRERequirement

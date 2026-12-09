package com.edde746.plezy.games;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import android.content.Context;
import android.content.ContextWrapper;
import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.security.PrivateKey;
import java.security.Signature;
import java.security.interfaces.RSAPublicKey;
import java.security.cert.X509Certificate;
import org.junit.Assume;
import org.junit.Before;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.robolectric.annotation.Config;

/** Exercise the prepared upstream implementation, including persisted identity reload. */
@RunWith(RobolectricTestRunner.class)
@Config(manifest = Config.NONE, sdk = 28)
public final class MoonlightCryptoCompatibilityTest {
  @Rule public final TemporaryFolder directory = new TemporaryFolder();
  private Class<?> providerClass;

  @Before
  public void requireOptionalEmbeddedEngine() throws Exception {
    try {
      providerClass = Class.forName("com.limelight.binding.crypto.AndroidCryptoProvider");
    } catch (ClassNotFoundException absent) {
      // -PplezyGamesEmbedded=false deliberately omits this module. Keep that
      // configuration compilable; the enabled/minified device test is strict.
      Assume.assumeNoException("Embedded Moonlight is not in this build", absent);
    }
  }

  private <T> T value(Object provider, String method, Class<T> type) throws Exception {
    return type.cast(providerClass.getMethod(method).invoke(provider));
  }

  @Test
  public void generatedRsaIdentityReloadsAndSignsWithPlatformProviders() throws Exception {
    ContextWrapper context = new ContextWrapper(RuntimeEnvironment.getApplication()) {
      @Override public File getFilesDir() { return directory.getRoot(); }
    };
    Object first = providerClass.getConstructor(Context.class).newInstance(context);
    X509Certificate certificate = value(first, "getClientCertificate", X509Certificate.class);
    PrivateKey privateKey = value(first, "getClientPrivateKey", PrivateKey.class);
    assertEquals(2048, ((RSAPublicKey) certificate.getPublicKey()).getModulus().bitLength());
    certificate.verify(certificate.getPublicKey());

    byte[] challenge = "Pleazyng pairing identity round trip".getBytes(StandardCharsets.UTF_8);
    Signature signer = Signature.getInstance("SHA256withRSA");
    signer.initSign(privateKey);
    signer.update(challenge);
    byte[] signature = signer.sign();

    Object reloaded = providerClass.getConstructor(Context.class).newInstance(context);
    X509Certificate restoredCertificate = value(reloaded, "getClientCertificate", X509Certificate.class);
    assertArrayEquals(certificate.getEncoded(), restoredCertificate.getEncoded());
    assertArrayEquals(privateKey.getEncoded(), value(reloaded, "getClientPrivateKey", PrivateKey.class).getEncoded());
    Signature verifier = Signature.getInstance("SHA256withRSA");
    verifier.initVerify(restoredCertificate);
    verifier.update(challenge);
    assertTrue(verifier.verify(signature));

    String pem = Files.readString(new File(directory.getRoot(), "client.crt").toPath());
    assertTrue(pem.startsWith("-----BEGIN CERTIFICATE-----\n"));
    assertFalse(pem.contains("\r"));
    assertArrayEquals(value(first, "getPemEncodedClientCertificate", byte[].class),
        value(reloaded, "getPemEncodedClientCertificate", byte[].class));
  }
}

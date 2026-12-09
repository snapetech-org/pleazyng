package com.edde746.plezy.games;

import static org.junit.Assert.assertNotNull;

import android.app.Activity;
import android.content.Context;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import java.util.Map;
import org.junit.Test;
import org.junit.runner.RunWith;

/** String-only access tests the shipped keep rules without adding app R8 roots. */
@RunWith(AndroidJUnit4.class)
public final class MoonlightReceiverReachabilityTest {
  private Class<?> target(String name) throws Exception {
    return Class.forName(name, true,
        InstrumentationRegistry.getInstrumentation().getTargetContext().getClassLoader());
  }

  @Test
  public void packagedJniInitializesAllCallbacksAndKeepsItsNativeNames() throws Exception {
    // The static initializer calls native init(), resolving every bridge* callback
    // in callbacks.c. A missing class, callback or packaged library fails here.
    Class<?> bridge = target("com.limelight.nvstream.jni.MoonBridge");
    assertNotNull(bridge.getMethod("getStageName", int.class).invoke(null, 1));
  }

  @Test
  public void hostReflectionAndXmlSurfaceSurviveShrinking() throws Exception {
    Class<?> adapter = target("org.snapetech.plezyng.games.EmbeddedGameStream");
    adapter.getMethod("execute", Context.class, String.class, Map.class);
    adapter.getMethod("artwork", Context.class, Map.class);
    adapter.getMethod("open", Activity.class, Map.class);
    adapter.getMethod("cancel");
    target("org.snapetech.plezyng.games.MoonlightStreamView")
        .getConstructor(Context.class, Map.class);
    target("com.limelight.ui.StreamView")
        .getConstructor(Context.class, android.util.AttributeSet.class);
  }
}

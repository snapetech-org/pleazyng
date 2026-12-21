import org.gradle.api.tasks.Sync

plugins {
  id("com.android.ai-pack")
}

aiPack {
  packName.set("motion_tensor")
  dynamicDelivery {
    deliveryType.set("on-demand")
  }
}

val generatedAssets = project(":app").layout.buildDirectory.dir("plezy-litert-ai-packs/motion_tensor/assets")
val stageModels = tasks.register<Sync>("stagePleazyngAiPackModels") {
  dependsOn(project(":app").tasks.named("stageAndroidLiteRtModels"))
  from(generatedAssets)
  into(layout.projectDirectory.dir("src/main/assets"))
}

tasks.matching { it.name.startsWith("merge") && it.name.endsWith("Assets") }.configureEach {
  dependsOn(stageModels)
}

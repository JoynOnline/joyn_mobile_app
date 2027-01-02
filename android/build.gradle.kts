allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// ✅ NEW: Force all plugins to compile against SDK 36
subprojects {
    afterEvaluate {
        // camera 0.11 needs this to compile, but does not declare it itself.
        if (name == "camera_android_camerax") {
            dependencies.add("compileOnly", "androidx.concurrent:concurrent-futures:1.2.0")
        }
        if (plugins.hasPlugin("com.android.library") ||
            plugins.hasPlugin("com.android.application")) {
            extensions.configure<com.android.build.gradle.BaseExtension>("android") {
                if (compileSdkVersion == null ||
                    (compileSdkVersion?.replace("android-", "")?.toIntOrNull() ?: 0) < 36) {
                    compileSdkVersion(36)
                }
            }
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
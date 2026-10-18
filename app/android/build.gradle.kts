allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// The Flutter tool looks for the APK under the FLUTTER project's build dir
// (<flutter>/build/app/outputs/flutter-apk/). The Gradle plugin copies the
// APK into `<:app buildDir>/outputs/flutter-apk/`, and `:app`'s buildDir is
// `<root>/build/app` — so the root build dir must be `<flutter>/build`
// (i.e. `../build` from android/), NOT `android/build`. With `file("build")`
// Gradle reported BUILD SUCCESSFUL but the tool couldn't find the APK.
rootProject.buildDir = file("../build")
subprojects {
    project.buildDir = file("${rootProject.buildDir}/${project.name}")
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.buildDir)
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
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

// Skrip aman untuk memaksa compileSdk 36 pada seluruh subproject
subprojects {
    val configureCompileSdk = Action<Project> {
        if (plugins.hasPlugin("com.android.application") || plugins.hasPlugin("com.android.library")) {
            extensions.findByType(com.android.build.gradle.BaseExtension::class.java)?.apply {
                compileSdkVersion(36)
            }
        }
    }

    if (state.executed) {
        configureCompileSdk.execute(this)
    } else {
        afterEvaluate(configureCompileSdk)
    }
}

// Nonaktifkan task CMake/Ninja milik jni agar tidak terkunci di Windows
subprojects {
    val disableJniNative = Action<Project> {
        if (project.name == "jni") {
            tasks.configureEach {
                if (name.contains("CMake") || name.contains("Ninja") || name.contains("ExternalNative")) {
                    enabled = false
                }
            }
        }
    }

    if (state.executed) {
        disableJniNative.execute(this)
    } else {
        afterEvaluate(disableJniNative)
    }
}
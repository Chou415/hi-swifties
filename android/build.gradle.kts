allprojects {
    repositories {
        google()
        mavenCentral()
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

// 本机内存有限（8G），插件的 lintVital 分析会吃光 Metaspace。
// 插件代码不归我们改，关掉这些 lint 任务，不影响构建产物。
subprojects {
    tasks.matching { it.name.startsWith("lintVital") || it.name == "lint" }
        .configureEach { enabled = false }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

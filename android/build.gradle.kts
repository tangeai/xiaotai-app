allprojects {
    repositories {
        google()
        mavenCentral()
        maven {
            url = uri("https://repo-sdk.tange-ai.com/repository/maven-public/")
            val mavenUser = System.getenv("TIRTC_MAVEN_USERNAME")
            val mavenPassword = System.getenv("TIRTC_MAVEN_PASSWORD")
            if (!mavenUser.isNullOrBlank() && !mavenPassword.isNullOrBlank()) {
                credentials {
                    username = mavenUser
                    password = mavenPassword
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

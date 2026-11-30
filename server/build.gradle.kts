plugins {
    kotlin("jvm") version "2.0.0"
    kotlin("plugin.serialization") version "2.0.0"
    application
}

repositories { mavenCentral() }

// The rules engine, the bots and the table memory are the SAME files the phone app uses: they are copied in at build time,
// so offline play and online play can never disagree about the rules.
val engineDir = layout.buildDirectory.dir("engine-src")
val syncEngine by tasks.registering(Copy::class) {
    from("../app/src/main/java/com/vclwrnz/tongitstv/game") {
        include("Models.kt", "TongitsEngine.kt", "TongitsAi.kt", "TableMemory.kt")
    }
    into(engineDir)
}
kotlin.sourceSets["main"].kotlin.srcDir(engineDir)
tasks.named("compileKotlin") { dependsOn(syncEngine) }

dependencies {
    implementation("io.ktor:ktor-server-core-jvm:2.3.12")
    implementation("io.ktor:ktor-server-netty-jvm:2.3.12")
    implementation("io.ktor:ktor-server-websockets-jvm:2.3.12")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.6.3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.8.1")
    implementation("com.google.firebase:firebase-admin:9.2.0")   // checks the Google sign-in token of every player
    implementation("ch.qos.logback:logback-classic:1.4.14")
}

kotlin { jvmToolchain(17) }
application { mainClass.set("com.vclwrnz.server.MainKt") }

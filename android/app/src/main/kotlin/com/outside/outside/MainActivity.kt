package com.outside.outside

import com.google.firebase.Firebase
import com.google.firebase.FirebaseApp
import com.google.firebase.ai.InferenceMode
import com.google.firebase.ai.InferenceSource
import com.google.firebase.ai.OnDeviceConfig
import com.google.firebase.ai.ai
import com.google.firebase.ai.type.GenerativeBackend
import com.google.firebase.ai.type.PublicPreviewAPI
import com.google.firebase.ai.type.content
import com.google.firebase.app
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FlutterActivity() {
    private val channelName = "com.outside.outside/hybrid_ai"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    private fun resolveAiFirebaseApp(): Pair<FirebaseApp, Boolean> {
        return try {
            FirebaseApp.getInstance("hybrid_ai_cloud") to true
        } catch (_: Exception) {
            Firebase.app to false
        }
    }

    private fun resolveBackend(isSecondaryApp: Boolean): GenerativeBackend {
        return if (isSecondaryApp) {
            GenerativeBackend.agentPlatform(location = "global")
        } else {
            GenerativeBackend.googleAI()
        }
    }

    @OptIn(PublicPreviewAPI::class)
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkOnDeviceStatus" -> {
                        scope.launch {
                            try {
                                // Check whether Android AICore / Gemini Nano is provisioned on this device
                                val status = withContext(Dispatchers.IO) {
                                    try {
                                        val (aiApp, isSecondary) = resolveAiFirebaseApp()
                                        val probeModel = Firebase.ai(
                                            app = aiApp,
                                            backend = resolveBackend(isSecondary)
                                        ).generativeModel(
                                            modelName = "gemini-3.8-flash",
                                            onDeviceConfig = OnDeviceConfig(
                                                mode = InferenceMode.ONLY_ON_DEVICE
                                            )
                                        )
                                        // Model instantiated; actual device readiness is validated on inference
                                        mapOf(
                                            "available" to true,
                                            "engine" to "Gemini Nano (AICore)",
                                            "platform" to "android",
                                            "detail" to "Firebase AI Logic hybrid SDK ready (PREFER_ON_DEVICE -> Gemini Cloud fallback)"
                                        )
                                    } catch (e: Exception) {
                                        mapOf(
                                            "available" to false,
                                            "engine" to "Gemini Cloud (Fallback)",
                                            "platform" to "android",
                                            "detail" to (e.message ?: "On-device Gemini Nano unavailable; using cloud fallback")
                                        )
                                    }
                                }
                                result.success(status)
                            } catch (e: Exception) {
                                result.success(
                                    mapOf(
                                        "available" to false,
                                        "engine" to "Gemini Cloud (Fallback)",
                                        "platform" to "android",
                                        "detail" to (e.message ?: "Status check error")
                                    )
                                )
                            }
                        }
                    }

                    "generateHybridContent" -> {
                        val prompt = call.argument<String>("prompt") ?: ""
                        val systemInstructionText = call.argument<String>("systemInstruction")
                        val modeStr = call.argument<String>("mode") ?: "prefer_on_device"
                        val cloudModel = call.argument<String>("cloudModel") ?: "gemini-3.8-flash"

                        val inferenceMode = when (modeStr) {
                            "only_on_device" -> InferenceMode.ONLY_ON_DEVICE
                            "only_in_cloud" -> InferenceMode.ONLY_IN_CLOUD
                            else -> InferenceMode.PREFER_ON_DEVICE
                        }

                        scope.launch {
                            val startMs = System.currentTimeMillis()
                            try {
                                val responseMap = withContext(Dispatchers.IO) {
                                    val (aiApp, isSecondary) = resolveAiFirebaseApp()
                                    val onDeviceConfig = OnDeviceConfig(mode = inferenceMode)
                                    val model = Firebase.ai(
                                        app = aiApp,
                                        backend = resolveBackend(isSecondary)
                                    ).generativeModel(
                                        modelName = cloudModel,
                                        onDeviceConfig = onDeviceConfig,
                                        systemInstruction = systemInstructionText?.let { text ->
                                            content { text(text) }
                                        }
                                    )

                                    val response = model.generateContent(prompt)
                                    val elapsed = System.currentTimeMillis() - startMs
                                    val isOnDevice = response.inferenceSource == InferenceSource.ON_DEVICE

                                    mapOf(
                                        "text" to (response.text ?: ""),
                                        "inferenceSource" to if (isOnDevice) "ON_DEVICE" else "IN_CLOUD",
                                        "engine" to if (isOnDevice) "Gemini Nano (AICore)" else "Gemini Cloud ($cloudModel)",
                                        "latencyMs" to elapsed
                                    )
                                }
                                result.success(responseMap)
                            } catch (e: Exception) {
                                result.error(
                                    "HYBRID_AI_ERROR",
                                    e.message ?: "Firebase AI Logic hybrid inference failed",
                                    null
                                )
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }
}

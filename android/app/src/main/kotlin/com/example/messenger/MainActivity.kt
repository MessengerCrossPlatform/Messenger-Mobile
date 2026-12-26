package com.example.messenger

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer

class MainActivity : AudioServiceActivity() {
    private val channelName = "messenger/updater"
    private val videoToolsChannelName = "messenger/video_tools"
    private val systemCameraChannelName = "messenger/system_camera"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrEmpty()) {
                            result.error("invalid_path", "Не указан путь к APK", null)
                            return@setMethodCallHandler
                        }
                        try {
                            installApk(path)
                            result.success(true)
                        } catch (error: SecurityException) {
                            result.error("permission_required", error.message, null)
                        } catch (error: Exception) {
                            result.error("install_failed", error.message, null)
                        }
                    }

                    "canInstallPackages" -> result.success(canInstallPackages())

                    "requestInstallPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                                .setData(Uri.parse("package:$packageName"))
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                        }
                        result.success(canInstallPackages())
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, systemCameraChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "openSystemCamera") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val intent = Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    if (intent.resolveActivity(packageManager) == null) {
                        result.error("camera_unavailable", "Не найдено приложение камеры", null)
                    } else {
                        startActivity(intent)
                        result.success(true)
                    }
                } catch (error: Exception) {
                    result.error("camera_unavailable", error.message, null)
                }
            }

        // Склейка фрагментов видеосообщения (пауза с предпросмотром,
        // продолжение записи) без перекодирования.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, videoToolsChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "concatVideos" -> {
                        val inputs = call.argument<List<String>>("inputs")
                        val output = call.argument<String>("output")
                        if (inputs.isNullOrEmpty() || output.isNullOrEmpty()) {
                            result.error(
                                "invalid_args",
                                "Не указаны фрагменты видео",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        if (inputs.size == 1) {
                            result.success(inputs.first())
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val merged = concatVideos(inputs, output)
                                runOnUiThread { result.success(merged) }
                            } catch (error: Exception) {
                                runOnUiThread {
                                    result.error(
                                        "concat_failed",
                                        error.message ?: "Не удалось склеить видео",
                                        null,
                                    )
                                }
                            }
                        }.start()
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun concatVideos(inputs: List<String>, outputPath: String): String {
        for (input in inputs) {
            if (!File(input).exists()) {
                throw IllegalStateException("Фрагмент видео не найден")
            }
        }
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()
        if (outputFile.exists()) outputFile.delete()

        var videoMime: String? = null
        var audioMime: String? = null
        var videoFormat: MediaFormat? = null
        var audioFormat: MediaFormat? = null
        val probe = MediaExtractor()
        try {
            probe.setDataSource(inputs.first())
            for (index in 0 until probe.trackCount) {
                val format = probe.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                if (videoMime == null && mime.startsWith("video/")) {
                    videoMime = mime
                    videoFormat = format
                } else if (audioMime == null && mime.startsWith("audio/")) {
                    audioMime = mime
                    audioFormat = format
                }
            }
        } finally {
            probe.release()
        }
        val firstVideoFormat = videoFormat
            ?: throw IllegalStateException("В записи нет видеодорожки")

        var muxer: MediaMuxer? = null
        var started = false
        try {
            val muxerInstance = MediaMuxer(
                outputPath,
                MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4,
            )
            muxer = muxerInstance
            try {
                if (firstVideoFormat.containsKey("rotation-degrees")) {
                    val rotation = firstVideoFormat.getInteger("rotation-degrees")
                    if (rotation != 0) muxerInstance.setOrientationHint(rotation)
                }
            } catch (_: Exception) {}

            val muxerTracks = IntArray(2) { -1 }
            muxerTracks[0] = muxerInstance.addTrack(firstVideoFormat)
            if (audioFormat != null) {
                muxerTracks[1] = muxerInstance.addTrack(audioFormat)
            }
            if (muxerTracks[0] < 0) {
                throw IllegalStateException("Не удалось создать видеодорожку")
            }
            muxerInstance.start()
            started = true

            val buffer = ByteBuffer.allocateDirect(4 * 1024 * 1024)
            val info = MediaCodec.BufferInfo()
            val trackOffsets = LongArray(2)

            for (inputPath in inputs) {
                val extractor = MediaExtractor()
                try {
                    extractor.setDataSource(inputPath)
                    for (kind in 0..1) {
                        val targetMime = if (kind == 0) videoMime else audioMime
                        val muxerTrack = muxerTracks[kind]
                        if (targetMime == null || muxerTrack < 0) continue

                        var inputTrack = -1
                        for (index in 0 until extractor.trackCount) {
                            val mime = extractor
                                .getTrackFormat(index)
                                .getString(MediaFormat.KEY_MIME)
                            if (mime != null && mime.startsWith(
                                    if (kind == 0) "video/" else "audio/",
                                )
                            ) {
                                inputTrack = index
                                break
                            }
                        }
                        if (inputTrack < 0) continue
                        extractor.selectTrack(inputTrack)

                        val format = extractor.getTrackFormat(inputTrack)
                        var fallbackDurationUs = 0L
                        try {
                            if (format.containsKey(MediaFormat.KEY_DURATION)) {
                                fallbackDurationUs =
                                    format.getLong(MediaFormat.KEY_DURATION)
                            }
                        } catch (_: Exception) {}

                        var firstPts = -1L
                        var lastPts = -1L
                        var previousPts = -1L
                        var lastDelta = 0L
                        while (true) {
                            val size = extractor.readSampleData(buffer, 0)
                            if (size < 0) break
                            val sampleTime = extractor.sampleTime
                            val flags = extractor.sampleFlags
                            extractor.advance()
                            if (sampleTime < 0) continue
                            if ((flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                                continue
                            }
                            if (firstPts < 0) firstPts = sampleTime
                            if (previousPts >= 0) lastDelta = sampleTime - previousPts
                            previousPts = sampleTime
                            lastPts = sampleTime

                            info.offset = 0
                            info.size = size
                            info.presentationTimeUs =
                                trackOffsets[kind] + (sampleTime - firstPts)
                            info.flags = flags
                            muxerInstance.writeSampleData(muxerTrack, buffer, info)
                        }

                        val relativeLast = if (lastPts >= firstPts && firstPts >= 0) lastPts - firstPts else 0L
                        val fallbackDelta = if (kind == 0) 33000L else 23000L
                        val observedDuration = if (lastPts >= firstPts && firstPts >= 0) {
                            relativeLast + if (lastDelta > 0) lastDelta else fallbackDelta
                        } else {
                            fallbackDurationUs
                        }
                        trackOffsets[kind] += maxOf(observedDuration, 1L)
                        extractor.unselectTrack(inputTrack)
                    }
                } finally {
                    extractor.release()
                }
            }

            muxerInstance.stop()
            started = false
            return outputPath
        } catch (error: Exception) {
            if (started) {
                try {
                    muxer?.stop()
                } catch (_: Exception) {}
            }
            if (outputFile.exists()) outputFile.delete()
            throw error
        } finally {
            try {
                muxer?.release()
            } catch (_: Exception) {}
        }
    }

    private fun canInstallPackages(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return packageManager.canRequestPackageInstalls()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "messages",
            "Сообщения",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Уведомления о новых сообщениях"
            enableVibration(true)
        }
        getSystemService(NotificationManager::class.java)
            ?.createNotificationChannel(channel)
    }

    private fun installApk(path: String) {
        val file = File(path)
        if (!file.exists()) {
            throw IllegalStateException("Файл обновления не найден")
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            val settingsIntent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                .setData(Uri.parse("package:$packageName"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(settingsIntent)
            throw SecurityException("Разрешите установку из этого источника")
        }

        val uri = FileProvider.getUriForFile(
            this,
            "$packageName.fileprovider",
            file,
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_ACTIVITY_NEW_TASK,
            )
        }
        startActivity(intent)
    }
}

package com.example.hi_swifties

import android.app.Activity
import android.content.ContentValues
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Base64
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {

    private val channelName = "hi_swifties/native"
    private val pickRequestCode = 4711
    private var pendingPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // 真实安装包版本：更新检测以此为准，避免版本常量没同步就「永远提示更新」
                    "appVersion" -> {
                        try {
                            val info = packageManager.getPackageInfo(packageName, 0)
                            val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                info.longVersionCode
                            } else {
                                @Suppress("DEPRECATION")
                                info.versionCode.toLong()
                            }
                            result.success(mapOf("version" to (info.versionName ?: ""), "build" to code))
                        } catch (e: Exception) {
                            result.error("VERSION_FAILED", e.message, null)
                        }
                    }
                    "pickImage" -> {
                        if (pendingPick != null) {
                            result.error("BUSY", "上一次选图还没结束", null)
                            return@setMethodCallHandler
                        }
                        pendingPick = result
                        try {
                            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                                type = "image/*"
                                addCategory(Intent.CATEGORY_OPENABLE)
                            }
                            startActivityForResult(
                                Intent.createChooser(intent, "选择图片"),
                                pickRequestCode
                            )
                        } catch (e: Exception) {
                            pendingPick = null
                            result.error("NO_PICKER", e.message ?: "无法打开相册", null)
                        }
                    }

                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.error("BAD_ARGS", "url 为空", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("NO_APP", e.message ?: "没有可打开的应用", null)
                        }
                    }

                    "saveImage" -> handleSaveImage(call, result)
                    "saveLocalImage" -> handleSaveLocalImage(call, result)
                    "saveToGallery" -> handleSaveToGallery(call, result)
                    "shareImage" -> handleShareImage(call, result)
                    "updateDir" -> {
                        val dir = File(filesDir, "updates")
                        if (!dir.exists()) dir.mkdirs()
                        result.success(dir.absolutePath)
                    }
                    "canInstallApk" -> {
                        val ok = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else true
                        result.success(ok)
                    }
                    "openInstallSettings" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val intent = Intent(
                                    android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                )
                                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(intent)
                                result.success(true)
                            } else {
                                result.success(false)
                            }
                        } catch (e: Exception) {
                            result.error("NO_SETTINGS", e.message ?: "打不开设置页", null)
                        }
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("BAD_ARGS", "path 为空", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val file = File(path)
                            if (!file.exists() || file.length() <= 0L) {
                                result.error("NO_FILE", "安装包不存在", null)
                                return@setMethodCallHandler
                            }
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                file
                            )
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL_FAIL", e.message ?: "启动安装器失败", null)
                        }
                    }

                    "alipayPay" -> {
                        val orderStr = call.argument<String>("orderStr")
                        if (orderStr.isNullOrBlank()) {
                            result.error("BAD_ARGS", "orderStr 为空", null)
                            return@setMethodCallHandler
                        }
                        // 官方支付宝 SDK：PayTask 必须在子线程调用；
                        // 这里只负责成功唤起收银台，支付是否成功以服务端查单/异步通知为准。
                        val activity = this
                        Thread {
                            try {
                                val payTask = com.alipay.sdk.app.PayTask(activity)
                                val payResult = payTask.payV2(orderStr, true)
                                android.util.Log.i(
                                    "AlipayPay",
                                    "resultStatus=${payResult["resultStatus"]} memo=${payResult["memo"]}"
                                )
                            } catch (e: Exception) {
                                android.util.Log.e("AlipayPay", "payV2 failed", e)
                            }
                        }.start()
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun handleSaveImage(call: MethodCall, result: MethodChannel.Result) {
        val b64 = call.argument<String>("base64")
        if (b64.isNullOrBlank()) {
            result.error("BAD_ARGS", "base64 为空", null)
            return
        }
        try {
            val bytes = Base64.decode(b64, Base64.DEFAULT)
            val dir = File(filesDir, "cards")
            if (!dir.exists()) dir.mkdirs()
            val target = File(dir, "card_" + System.currentTimeMillis() + ".png")
            FileOutputStream(target).use { it.write(bytes) }
            result.success(target.absolutePath)
        } catch (e: Exception) {
            result.error("SAVE_FAIL", e.message ?: "保存失败", null)
        }
    }

    private fun handleSaveLocalImage(call: MethodCall, result: MethodChannel.Result) {
        val src = call.argument<String>("path")
        if (src.isNullOrBlank()) {
            result.error("BAD_ARGS", "path 为空", null)
            return
        }
        try {
            val file = File(src)
            if (!file.exists()) {
                result.error("NO_FILE", "原图不存在", null)
                return
            }
            val dir = File(filesDir, "cards")
            if (!dir.exists()) dir.mkdirs()
            val ext = file.extension.ifEmpty { "jpg" }
            val target = File(dir, "img_" + System.currentTimeMillis() + "." + ext)
            file.copyTo(target, overwrite = true)
            result.success(target.absolutePath)
        } catch (e: Exception) {
            result.error("COPY_FAIL", e.message ?: "保存失败", null)
        }
    }

    /// 保存图片到系统公共相册（Pictures/HiSwifties），支持本地文件路径或 base64 PNG。
    private fun handleSaveToGallery(call: MethodCall, result: MethodChannel.Result) {
        try {
            val bytes: ByteArray
            val name: String
            val pathArg = call.argument<String>("path")
            if (!pathArg.isNullOrBlank()) {
                val file = File(pathArg)
                if (!file.exists()) {
                    result.error("NO_FILE", "原图不存在", null)
                    return
                }
                bytes = file.readBytes()
                name = file.name
            } else {
                val b64 = call.argument<String>("base64")
                if (b64.isNullOrBlank()) {
                    result.error("BAD_ARGS", "无图片数据", null)
                    return
                }
                bytes = Base64.decode(b64, Base64.DEFAULT)
                name = "card_" + System.currentTimeMillis() + ".png"
            }
            val mime = if (name.lowercase().endsWith(".png")) "image/png" else "image/jpeg"
            val saved = insertIntoGallery(bytes, name, mime)
            result.success(saved)
        } catch (e: Exception) {
            result.error("GALLERY_FAIL", e.message ?: "保存失败", null)
        }
    }

    /// 调起系统分享面板分享一张图片（本地路径或 base64 PNG），经 FileProvider 授读权限。
    private fun handleShareImage(call: MethodCall, result: MethodChannel.Result) {
        try {
            val bytes: ByteArray
            val fileName: String
            val pathArg = call.argument<String>("path")
            if (!pathArg.isNullOrBlank()) {
                val file = File(pathArg)
                if (!file.exists()) {
                    result.error("NO_FILE", "图片不存在", null)
                    return
                }
                bytes = file.readBytes()
                fileName = file.name
            } else {
                val b64 = call.argument<String>("base64")
                if (b64.isNullOrBlank()) {
                    result.error("BAD_ARGS", "无图片数据", null)
                    return
                }
                bytes = Base64.decode(b64, Base64.DEFAULT)
                fileName = "share_" + System.currentTimeMillis() + ".png"
            }
            val dir = File(filesDir, "cards")
            if (!dir.exists()) dir.mkdirs()
            val target = File(
                dir,
                if (fileName.lowercase().endsWith(".png")) fileName
                else "share_${System.currentTimeMillis()}.png"
            )
            FileOutputStream(target).use { it.write(bytes) }
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                target
            )
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "image/png"
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(Intent.createChooser(intent, "分享二维码"))
            result.success(true)
        } catch (e: Exception) {
            result.error("SHARE_FAIL", e.message ?: "分享失败", null)
        }
    }

    private fun insertIntoGallery(bytes: ByteArray, name: String, mime: String): String {
        val resolver = contentResolver
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, name)
                put(MediaStore.Images.Media.MIME_TYPE, mime)
                put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/HiSwifties")
            }
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("无法创建相册条目")
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("无法写入相册")
            return uri.toString()
        }
        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
            "HiSwifties"
        )
        if (!dir.exists()) dir.mkdirs()
        val target = File(dir, name)
        FileOutputStream(target).use { it.write(bytes) }
        return target.absolutePath
    }

    @Deprecated("FlutterActivity 仍通过该方法转发插件结果")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != pickRequestCode) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingPick
        pendingPick = null
        if (result == null) return

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val dir = File(filesDir, "picked")
            if (!dir.exists()) dir.mkdirs()
            val target = File(dir, "img_" + System.currentTimeMillis() + ".jpg")
            val input = contentResolver.openInputStream(uri)
            if (input == null) {
                result.error("READ_FAIL", "读取图片失败", null)
                return
            }
            // 手机原图动辄 5-10MB，上传必然超时。这里先压到长边 1600、JPEG 82，
            // 一般只剩 200-500KB，发帖、换头像、评论配图都能一次传上去。
            val saved = input.use { stream -> compressToFile(stream, target) }
            if (!saved) {
                result.error("COPY_FAIL", "图片压缩失败，换一张试试", null)
                return
            }
            result.success(target.absolutePath)
        } catch (e: Exception) {
            result.error("COPY_FAIL", e.message ?: "保存图片失败", null)
        }
    }

    /// 把输入流里的图片解码、等比缩到长边 1600、按 JPEG 82 存盘。
    /// 解码失败时退回原始字节复制，保证不会因为压缩把图弄丢。
    private fun compressToFile(input: java.io.InputStream, target: File): Boolean {
        val raw = try {
            input.readBytes()
        } catch (e: Exception) {
            return false
        }
        if (raw.isEmpty()) return false

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(raw, 0, raw.size, bounds)

        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
            return try {
                FileOutputStream(target).use { it.write(raw) }
                true
            } catch (e: Exception) {
                false
            }
        }

        var sample = 1
        var longest = maxOf(bounds.outWidth, bounds.outHeight)
        while (longest / sample > 1600) sample *= 2

        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        val decoded = try {
            BitmapFactory.decodeByteArray(raw, 0, raw.size, opts)
        } catch (e: OutOfMemoryError) {
            null
        } ?: return try {
            FileOutputStream(target).use { it.write(raw) }
            true
        } catch (e: Exception) {
            false
        }

        val scale = 1600f / maxOf(decoded.width, decoded.height)
        val bmp = if (scale < 1f) {
            Bitmap.createScaledBitmap(
                decoded,
                (decoded.width * scale).toInt().coerceAtLeast(1),
                (decoded.height * scale).toInt().coerceAtLeast(1),
                true
            )
        } else {
            decoded
        }

        return try {
            FileOutputStream(target).use { out ->
                bmp.compress(Bitmap.CompressFormat.JPEG, 82, out)
            }
            true
        } catch (e: Exception) {
            false
        } finally {
            if (bmp != decoded) bmp.recycle()
            decoded.recycle()
        }
    }
}

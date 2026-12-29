package com.tagzero.app

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.charset.StandardCharsets

/**
 * Channel native TagZero.
 *
 * - `shareText`: membuka share sheet Android untuk teks promo (ACTION_SEND text/plain).
 * - `shareBackup`: menulis JSON backup ke `cacheDir/exports/`, lalu membagikan berkas
 *   lewat FileProvider (`<applicationId>.fileprovider`) dengan izin baca sementara.
 * - `scanInstalledGames`: membaca aplikasi berkategori game secara lokal (opt-in).
 */
class MainActivity : FlutterActivity() {
    private val channelName = "com.tagzero.app/native"
    private val maxBackupBytes = 2 * 1024 * 1024
    private val maxExportsKept = 5
    private val exportDirName = "exports"
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "shareText" -> handleShareText(call, result)
                        "shareBackup" -> handleShareBackup(call, result)
                        "scanInstalledGames" -> handleScanInstalledGames(result)
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("NATIVE_ERROR", error.message ?: "Operasi native gagal", null)
                }
            }
    }

    private fun handleShareText(call: MethodCall, result: MethodChannel.Result) {
        val text = call.argument<String>("text")?.trim().orEmpty()
        if (text.isEmpty()) {
            result.error("INVALID_ARGUMENT", "Teks promo kosong", null)
            return
        }
        val subject = call.argument<String>("subject")?.trim().orEmpty()

        val sendIntent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
            if (subject.isNotEmpty()) putExtra(Intent.EXTRA_SUBJECT, subject)
        }
        try {
            startActivity(Intent.createChooser(sendIntent, "Bagikan promo"))
            result.success(null)
        } catch (error: ActivityNotFoundException) {
            result.error("NO_SHARE_TARGET", "Tidak ada aplikasi untuk membagikan teks", null)
        }
    }

    private fun handleShareBackup(call: MethodCall, result: MethodChannel.Result) {
        val json = call.argument<String>("json") ?: ""
        if (json.isBlank()) {
            result.error("INVALID_ARGUMENT", "Isi backup kosong", null)
            return
        }
        if (json.toByteArray(StandardCharsets.UTF_8).size > maxBackupBytes) {
            result.error("BACKUP_TOO_LARGE", "Berkas backup melebihi batas 2 MB", null)
            return
        }

        val safeName = sanitizeBackupFileName(call.argument<String>("fileName"))
        val exportsDir = File(cacheDir, exportDirName)
        if (!exportsDir.exists() && !exportsDir.mkdirs()) {
            result.error("IO_ERROR", "Folder ekspor tidak dapat dibuat", null)
            return
        }
        val file = File(exportsDir, safeName)
        try {
            file.writeText(json, StandardCharsets.UTF_8)
        } catch (error: Exception) {
            result.error("IO_ERROR", "Backup gagal ditulis: ${error.message}", null)
            return
        }
        pruneOldExports(exportsDir, keepFile = file)

        val authority = "$packageName.fileprovider"
        val uri = try {
            FileProvider.getUriForFile(this, authority, file)
        } catch (error: Exception) {
            result.error("PROVIDER_ERROR", "URI backup gagal dibuat: ${error.message}", null)
            return
        }

        val sendIntent = Intent(Intent.ACTION_SEND).apply {
            type = "application/json"
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_SUBJECT, "Backup TagZero")
            clipData = ClipData.newUri(contentResolver, safeName, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            val chooser = Intent.createChooser(sendIntent, "Bagikan backup TagZero").apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(chooser)
            result.success(safeName)
        } catch (error: ActivityNotFoundException) {
            result.error("NO_SHARE_TARGET", "Tidak ada aplikasi untuk membagikan backup", null)
        }
    }

    /**
     * Query PackageManager dijalankan di luar main thread. Semua balasan
     * `result.success`/`result.error` diposting kembali ke main thread.
     */
    private fun handleScanInstalledGames(result: MethodChannel.Result) {
        val pm = packageManager
        val selfPackage = packageName
        Thread {
            try {
                val games = queryInstalledGames(pm, selfPackage)
                mainHandler.post { result.success(games) }
            } catch (error: Exception) {
                mainHandler.post {
                    result.error(
                        "SCAN_FAILED",
                        error.message ?: "Gagal memindai game di perangkat",
                        null,
                    )
                }
            }
        }.start()
    }

    private fun queryInstalledGames(
        pm: PackageManager,
        selfPackage: String,
    ): List<Map<String, String>> {
        val applications = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getInstalledApplications(PackageManager.ApplicationInfoFlags.of(0L))
        } else {
            @Suppress("DEPRECATION")
            pm.getInstalledApplications(0)
        }
        val games = mutableListOf<Map<String, String>>()
        for (app in applications) {
            if (app.packageName == selfPackage) continue
            val isGame = isGameApplication(app)
            if (!isGame) continue
            val versionName = try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    pm.getPackageInfo(
                        app.packageName,
                        PackageManager.PackageInfoFlags.of(0L),
                    ).versionName.orEmpty()
                } else {
                    @Suppress("DEPRECATION")
                    pm.getPackageInfo(app.packageName, 0).versionName.orEmpty()
                }
            } catch (_: PackageManager.NameNotFoundException) {
                continue
            }
            games.add(
                mapOf(
                    "appName" to pm.getApplicationLabel(app).toString(),
                    "packageName" to app.packageName,
                    "versionName" to versionName,
                ),
            )
        }
        games.sortBy { it["appName"]?.lowercase() ?: "" }
        return games
    }

    private fun isGameApplication(app: ApplicationInfo): Boolean {
        val categoryGame = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            app.category == ApplicationInfo.CATEGORY_GAME
        val categoryFallbackAllowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            app.category == ApplicationInfo.CATEGORY_UNDEFINED
        @Suppress("DEPRECATION")
        val flagGame = (app.flags and ApplicationInfo.FLAG_IS_GAME) != 0
        return categoryGame || (categoryFallbackAllowed && flagGame)
    }

    /**
     * Nama berkas hanya boleh huruf/angka/titik/strip/garis bawah, selalu berakhiran `.json`,
     * tanpa komponen path dan tanpa titik di awal. Nama kosong/tidak aman menjadi fallback.
     */
    private fun sanitizeBackupFileName(raw: String?): String {
        val base = (raw ?: "").substringAfterLast('/').substringAfterLast('\\').trim()
        var stem = base.removeSuffix(".json").removeSuffix(".JSON")
        stem = stem.replace(Regex("[^A-Za-z0-9._-]"), "-")
        stem = stem.replace(Regex("\\.{2,}"), ".")
        stem = stem.trimStart('.', '-', '_')
        if (stem.length > 80) stem = stem.substring(0, 80)
        if (stem.isEmpty()) stem = "tagzero-backup"
        return "$stem.json"
    }

    private fun pruneOldExports(exportsDir: File, keepFile: File) {
        val exports = exportsDir.listFiles()
            ?.filter { it.isFile && it.extension.equals("json", ignoreCase = true) }
            ?.sortedByDescending { it.lastModified() }
            ?: return
        var kept = 0
        for (export in exports) {
            if (export.absolutePath == keepFile.absolutePath) {
                kept++
                continue
            }
            if (kept < maxExportsKept) {
                kept++
            } else {
                export.delete()
            }
        }
    }
}

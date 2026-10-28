package com.example.tracker_osm

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintJob
import android.print.PrintManager
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val updateChannel = "tracker_osm/app_update"
    private val orderPrintChannel = "tracker_osm/order_print"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updateChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        result.success(installApk(path))
                    }
                    "canRequestPackageInstalls" -> {
                        result.success(canRequestPackageInstalls())
                    }
                    "openInstallPermissionSettings" -> {
                        openInstallPermissionSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, orderPrintChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "printPdf" -> {
                        val path = call.argument<String>("path")
                        val jobName = call.argument<String>("jobName")
                        printPdf(path, jobName, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun installApk(path: String?): Map<String, String> {
        if (path.isNullOrBlank()) {
            return failure("Ruta APK vacia.")
        }

        val apkFile = File(path)
        if (!apkFile.exists()) {
            return failure("APK no encontrado.")
        }

        if (!canRequestPackageInstalls()) {
            return mapOf(
                "status" to "permissionRequired",
                "message" to "Android requiere autorizar instalaciones desde Territorio Atlas."
            )
        }

        return try {
            val uri = FileProvider.getUriForFile(
                this,
                "${applicationContext.packageName}.fileprovider",
                apkFile
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                putExtra(Intent.EXTRA_NOT_UNKNOWN_SOURCE, true)
                putExtra(Intent.EXTRA_RETURN_RESULT, true)
            }
            startActivity(intent)
            mapOf("status" to "launched", "message" to "Instalador abierto.")
        } catch (error: Exception) {
            failure(error.message ?: "No se pudo abrir el instalador.")
        }
    }

    private fun canRequestPackageInstalls(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun openInstallPermissionSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            )
        } else {
            Intent(Settings.ACTION_SECURITY_SETTINGS)
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    private fun printPdf(
        path: String?,
        jobName: String?,
        result: MethodChannel.Result
    ) {
        if (path.isNullOrBlank()) {
            result.success(failure("Ruta PDF vacia."))
            return
        }

        val pdfFile = File(path)
        if (!pdfFile.exists()) {
            result.success(failure("PDF no encontrado."))
            return
        }

        return try {
            val printManager = getSystemService(Context.PRINT_SERVICE) as PrintManager
            val mediaSize = PrintAttributes.MediaSize("TA_THERMAL_80MM", "80 mm", 3150, 11000)
            val attributes = PrintAttributes.Builder()
                .setMediaSize(mediaSize)
                .setColorMode(PrintAttributes.COLOR_MODE_MONOCHROME)
                .build()
            val printJob = printManager.print(
                jobName?.takeIf { it.isNotBlank() } ?: "Ticket pedido",
                PdfDocumentAdapter(pdfFile),
                attributes
            )
            awaitPrintCompletion(printJob, result)
        } catch (error: Exception) {
            result.success(failure(error.message ?: "No se pudo iniciar la impresion."))
        }
    }

    private fun awaitPrintCompletion(
        printJob: PrintJob,
        result: MethodChannel.Result
    ) {
        val handler = Handler(Looper.getMainLooper())
        fun checkStatus() {
            when {
                printJob.isCompleted -> result.success(
                    mapOf("status" to "completed", "message" to "Impresion completada.")
                )
                printJob.isCancelled -> result.success(
                    mapOf("status" to "cancelled", "message" to "Impresion cancelada.")
                )
                printJob.isFailed -> result.success(
                    failure("No se pudo completar la impresion.")
                )
                else -> handler.postDelayed({ checkStatus() }, 250)
            }
        }
        checkStatus()
    }

    private fun failure(message: String): Map<String, String> {
        return mapOf("status" to "failed", "message" to message)
    }

    private class PdfDocumentAdapter(private val file: File) : PrintDocumentAdapter() {
        override fun onLayout(
            oldAttributes: PrintAttributes?,
            newAttributes: PrintAttributes?,
            cancellationSignal: CancellationSignal?,
            callback: LayoutResultCallback?,
            extras: Bundle?
        ) {
            if (cancellationSignal?.isCanceled == true) {
                callback?.onLayoutCancelled()
                return
            }

            val info = PrintDocumentInfo.Builder(file.name)
                .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                .setPageCount(PrintDocumentInfo.PAGE_COUNT_UNKNOWN)
                .build()
            callback?.onLayoutFinished(info, true)
        }

        override fun onWrite(
            pages: Array<out PageRange>?,
            destination: ParcelFileDescriptor?,
            cancellationSignal: CancellationSignal?,
            callback: WriteResultCallback?
        ) {
            if (cancellationSignal?.isCanceled == true) {
                callback?.onWriteCancelled()
                return
            }

            if (destination == null) {
                callback?.onWriteFailed("Destino de impresion no disponible.")
                return
            }

            try {
                FileInputStream(file).use { input ->
                    FileOutputStream(destination.fileDescriptor).use { output ->
                        input.copyTo(output)
                    }
                }
                callback?.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
            } catch (error: Exception) {
                callback?.onWriteFailed(error.message ?: "No se pudo escribir el PDF.")
            }
        }
    }
}

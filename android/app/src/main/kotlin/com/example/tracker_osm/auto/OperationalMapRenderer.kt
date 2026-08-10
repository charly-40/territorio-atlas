package com.example.tracker_osm.auto

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import androidx.car.app.SurfaceCallback
import androidx.car.app.SurfaceContainer
import kotlin.math.cos

class OperationalMapRenderer : SurfaceCallback {
    private var container: SurfaceContainer? = null
    private var stableArea: Rect? = null
    private var snapshot = AutoOperationSnapshot(null, null, emptyList(), emptyList(), false)
    private var position: GeoPoint? = null
    private var nearest: AutoClient? = null
    private var zoom = 1f
    private var panX = 0f
    private var panY = 0f

    @Synchronized
    fun update(newSnapshot: AutoOperationSnapshot, location: GeoPoint?, nearestClient: AutoClient?) {
        snapshot = newSnapshot
        position = location
        nearest = nearestClient
        draw()
    }

    // Callbacks oficiales del mapa de Android Auto. El host entrega una Surface segura para
    // dibujar; no existe una vista Flutter embebible dentro de la UI de Auto.
    @Synchronized override fun onSurfaceAvailable(surfaceContainer: SurfaceContainer) { container = surfaceContainer; draw() }
    @Synchronized override fun onSurfaceDestroyed(surfaceContainer: SurfaceContainer) { if (container?.surface == surfaceContainer.surface) container = null }
    @Synchronized override fun onStableAreaChanged(stableArea: Rect) { this.stableArea = Rect(stableArea); draw() }
    @Synchronized override fun onScroll(distanceX: Float, distanceY: Float) { panX -= distanceX; panY -= distanceY; draw() }
    @Synchronized override fun onScale(focusX: Float, focusY: Float, scaleFactor: Float) { zoom = (zoom * scaleFactor).coerceIn(0.7f, 8f); draw() }

    private fun draw() {
        val target = container ?: return
        val surface = target.surface ?: return
        if (!surface.isValid) return
        var canvas: Canvas? = null
        try {
            canvas = surface.lockCanvas(null)
            drawFrame(canvas, target.width, target.height)
        } finally {
            if (canvas != null) surface.unlockCanvasAndPost(canvas)
        }
    }

    private fun drawFrame(canvas: Canvas, width: Int, height: Int) {
        canvas.drawColor(Color.rgb(239, 242, 238))
        val area = stableArea ?: Rect(0, 0, width, height)
        drawGrid(canvas, area)
        val points = snapshot.routePoints + snapshot.clients.map { it.position } + listOfNotNull(position)
        if (points.isEmpty()) return
        val projector = Projector(points, area, zoom, panX, panY)

        val routePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(25, 103, 210)
            strokeWidth = 8f
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        snapshot.routePoints.zipWithNext().forEach { (a, b) ->
            val pa = projector.project(a)
            val pb = projector.project(b)
            canvas.drawLine(pa.first, pa.second, pb.first, pb.second, routePaint)
        }

        snapshot.clients.forEach { client ->
            val p = projector.project(client.position)
            val selected = client.id == nearest?.id
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = if (selected) Color.rgb(255, 179, 0) else Color.rgb(183, 28, 28)
                style = Paint.Style.FILL
            }
            canvas.drawCircle(p.first, p.second, if (selected) 18f else 12f, paint)
            if (selected) {
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = 5f
                paint.color = Color.WHITE
                canvas.drawCircle(p.first, p.second, 21f, paint)
            }
        }

        position?.let {
            val p = projector.project(it)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(80, 20, 110, 230) }
            canvas.drawCircle(p.first, p.second, 28f, paint)
            paint.color = Color.rgb(20, 110, 230)
            canvas.drawCircle(p.first, p.second, 11f, paint)
        }
    }

    private fun drawGrid(canvas: Canvas, area: Rect) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(210, 215, 210); strokeWidth = 2f }
        var x = area.left
        while (x < area.right) { canvas.drawLine(x.toFloat(), area.top.toFloat(), x.toFloat(), area.bottom.toFloat(), paint); x += 96 }
        var y = area.top
        while (y < area.bottom) { canvas.drawLine(area.left.toFloat(), y.toFloat(), area.right.toFloat(), y.toFloat(), paint); y += 96 }
    }

    private class Projector(points: List<GeoPoint>, area: Rect, zoom: Float, panX: Float, panY: Float) {
        private val centerLat = points.map { it.latitude }.average()
        private val centerLng = points.map { it.longitude }.average()
        private val lngCorrection = cos(Math.toRadians(centerLat)).coerceAtLeast(0.1)
        private val centerX = area.exactCenterX() + panX
        private val centerY = area.exactCenterY() + panY
        private val scale: Double

        init {
            val lngSpan = points.maxOf { it.longitude } - points.minOf { it.longitude }
            val latSpan = points.maxOf { it.latitude } - points.minOf { it.latitude }
            scale = minOf(area.width() * 0.78 / (lngSpan * lngCorrection).coerceAtLeast(0.0002), area.height() * 0.78 / latSpan.coerceAtLeast(0.0002)) * zoom
        }

        fun project(point: GeoPoint): Pair<Float, Float> = Pair(
            (centerX + (point.longitude - centerLng) * lngCorrection * scale).toFloat(),
            (centerY - (point.latitude - centerLat) * scale).toFloat(),
        )
    }
}

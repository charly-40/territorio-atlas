package com.example.tracker_osm.auto

import kotlin.math.*

object GeoDistance {
    private const val EARTH_RADIUS_METERS = 6_371_000.0
    fun meters(a: GeoPoint, b: GeoPoint): Double {
        val dLat = Math.toRadians(b.latitude - a.latitude)
        val dLng = Math.toRadians(b.longitude - a.longitude)
        val lat1 = Math.toRadians(a.latitude)
        val lat2 = Math.toRadians(b.latitude)
        val h = sin(dLat / 2).pow(2) + cos(lat1) * cos(lat2) * sin(dLng / 2).pow(2)
        return 2 * EARTH_RADIUS_METERS * asin(sqrt(h))
    }
}

class StableLocationFilter(private val clockMillis: () -> Long = System::currentTimeMillis) {
    private var previous: GeoPoint? = null
    private var previousAt: Long? = null
    fun accept(position: GeoPoint): Boolean {
        val now = clockMillis()
        val old = previous
        val oldAt = previousAt
        if (old != null && oldAt != null && now > oldAt) {
            val speedKmh = GeoDistance.meters(old, position) / ((now - oldAt) / 1000.0) * 3.6
            if (speedKmh > 150.0) return false
        }
        previous = position
        previousAt = now
        return true
    }
}

data class ProximityResult(val nearest: AutoClient?, val distanceMeters: Double?, val contextualClient: AutoClient?)

/**
 * Implementación nativa equivalente a la detección de proximidad de FollowModeService.
 *
 * Se porta a Kotlin porque CarAppService no puede invocar directamente clases Dart existentes
 * sin introducir un FlutterEngine/MethodChannel adicional. La clase no escribe visitas ni estados.
 */
class FollowModeProximity(private val clockMillis: () -> Long = System::currentTimeMillis) {
    private data class Evidence(var firstSeen: Long, var lastSeen: Long, var hits: Int, var best: Double)
    private val evidence = mutableMapOf<Int, Evidence>()

    fun process(position: GeoPoint, clients: List<AutoClient>): ProximityResult {
        val now = clockMillis()
        val distances = clients.map { it to GeoDistance.meters(position, it.position) }.sortedBy { it.second }
        evidence.entries.removeAll { now - it.value.lastSeen > 18_000L }
        val candidates = distances.filter { it.second <= 35.0 }
        candidates.forEach { (client, distance) ->
            val item = evidence[client.id]
            if (item == null) evidence[client.id] = Evidence(now, now, 1, distance) else {
                item.lastSeen = now
                item.hits++
                item.best = min(item.best, distance)
            }
        }
        val confirmed = candidates.firstOrNull { (client, _) ->
            val item = evidence.getValue(client.id)
            item.hits >= 2 && now - item.firstSeen >= 7_000L && item.best <= 24.0
        }?.first
        val nearest = distances.firstOrNull()
        return ProximityResult(nearest?.first, nearest?.second, confirmed)
    }
}

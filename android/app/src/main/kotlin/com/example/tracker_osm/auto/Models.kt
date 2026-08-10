package com.example.tracker_osm.auto

data class GeoPoint(val latitude: Double, val longitude: Double)

data class AutoClient(
    val id: Int,
    val name: String,
    val position: GeoPoint,
    val visitStatus: String,
    val hasSuggestedOrder: Boolean,
)

data class AutoOperationSnapshot(
    val route: Int?,
    val frequency: Int?,
    val clients: List<AutoClient>,
    val routePoints: List<GeoPoint>,
    val sourceAvailable: Boolean,
)

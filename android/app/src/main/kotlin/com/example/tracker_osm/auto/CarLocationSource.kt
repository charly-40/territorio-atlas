package com.example.tracker_osm.auto

import android.Manifest
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Looper
import androidx.car.app.CarContext

class CarLocationSource(
    private val carContext: CarContext,
    private val onLocation: (GeoPoint) -> Unit,
    private val onPermissionMissing: () -> Unit,
) : LocationListener {
    private val manager = carContext.getSystemService(LocationManager::class.java)
    private var running = false

    fun start() {
        if (running) return
        if (!hasPermission()) {
            // Solicitud de permisos usando la API de Car App Library; se resuelve en el teléfono.
            carContext.requestPermissions(
                listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION),
            ) { granted, _ ->
                if (Manifest.permission.ACCESS_FINE_LOCATION in granted || Manifest.permission.ACCESS_COARSE_LOCATION in granted) {
                    start()
                } else {
                    onPermissionMissing()
                }
            }
            return
        }

        running = true
        // Fuente GPS del mismo dispositivo/proceso. No persiste puntos ni modifica sesiones.
        listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
            .filter(manager::isProviderEnabled)
            .forEach { provider ->
                manager.requestLocationUpdates(provider, 1_000L, 1f, this, Looper.getMainLooper())
                manager.getLastKnownLocation(provider)?.let(::onLocationChanged)
            }
    }

    fun stop() {
        if (running) manager.removeUpdates(this)
        running = false
    }

    private fun hasPermission(): Boolean =
        carContext.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
            carContext.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED

    override fun onLocationChanged(location: Location) {
        onLocation(GeoPoint(location.latitude, location.longitude))
    }

    @Deprecated("Deprecated by Android")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
}

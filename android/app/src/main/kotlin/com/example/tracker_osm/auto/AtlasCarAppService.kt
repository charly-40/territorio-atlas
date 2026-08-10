package com.example.tracker_osm.auto

import android.content.pm.ApplicationInfo
import androidx.car.app.CarAppService
import androidx.car.app.Session
import androidx.car.app.validation.HostValidator

/** Punto de entrada oficial de Android Auto dentro del mismo APK/proceso. */
class AtlasCarAppService : CarAppService() {
    override fun onCreateSession(): Session = AtlasCarSession()

    override fun createHostValidator(): HostValidator =
        if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) {
            HostValidator.ALLOW_ALL_HOSTS_VALIDATOR
        } else {
            HostValidator.Builder(this).build()
        }
}

package com.example.tracker_osm.auto

import android.content.Intent
import androidx.car.app.Screen
import androidx.car.app.Session

class AtlasCarSession : Session() {
    override fun onCreateScreen(intent: Intent): Screen = AtlasAutoMapScreen(carContext)
}

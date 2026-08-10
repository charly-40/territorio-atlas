package com.example.tracker_osm.auto

import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.model.Pane
import androidx.car.app.model.PaneTemplate
import androidx.car.app.model.Row
import androidx.car.app.model.Template

class AtlasAutoMapScreen(carContext: CarContext) : Screen(carContext) {
    override fun onGetTemplate(): Template =
        PaneTemplate.Builder(
            Pane.Builder()
                .addRow(Row.Builder().setTitle("Android Auto operativo").build())
                .build(),
        )
            .setTitle("Territorio Atlas")
            .build()
}

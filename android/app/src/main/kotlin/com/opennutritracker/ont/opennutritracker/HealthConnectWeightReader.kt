package com.opennutritracker.ont.opennutritracker

import android.content.Context
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import java.time.Instant

/**
 * Fork-only reader for the latest body weight in Health Connect.
 *
 * Kept apart from [HealthConnectWorkoutReader] and [HealthConnectStepsReader]
 * so upstream's workout imports and the extra `READ_WEIGHT` permission stay
 * easy to separate at merge time. Nothing is written back: the Movement
 * screen only shows the value and, on a second tap, copies it into the app's
 * own weight log.
 *
 * Smart scales and health apps write [WeightRecord]s to Health Connect; this
 * reader picks the freshest one in the requested range. Paging is followed to
 * exhaustion so a long range cannot hide a later record on a second page.
 */
object HealthConnectWeightReader {

    /** The single read grant the Movement screen asks for on a user tap. */
    val readPermission: String = HealthPermission.getReadPermission(WeightRecord::class)

    /**
     * Whether the weight read grant is already held. The permission dialog is
     * only launched when this is false, so a repeat tap reads without asking
     * again.
     */
    suspend fun hasReadPermission(context: Context): Boolean =
        HealthConnectClient.getOrCreate(context)
            .permissionController
            .getGrantedPermissions()
            .contains(readPermission)

    /**
     * The newest weight record that falls inside `[fromMillis, toMillis)`, as
     * `{kilograms, timeMillis}`, or null when Health Connect has none.
     *
     * Only the weight and the moment of the measurement leave this function;
     * the app files the reading under the local day of [WeightRecord.time].
     */
    suspend fun readLatestWeight(
        context: Context,
        fromMillis: Long,
        toMillis: Long,
    ): Map<String, Any>? {
        if (toMillis <= fromMillis) return null

        val client = HealthConnectClient.getOrCreate(context)
        val timeRange = TimeRangeFilter.between(
            Instant.ofEpochMilli(fromMillis),
            Instant.ofEpochMilli(toMillis),
        )

        var latest: WeightRecord? = null
        var pageToken: String? = null
        do {
            val response = client.readRecords(
                ReadRecordsRequest(
                    recordType = WeightRecord::class,
                    timeRangeFilter = timeRange,
                    pageToken = pageToken,
                ),
            )
            for (record in response.records) {
                if (latest == null || record.time.isAfter(latest.time)) {
                    latest = record
                }
            }
            pageToken = response.pageToken
        } while (pageToken != null)

        val record = latest ?: return null
        return mapOf(
            "kilograms" to record.weight.inKilograms,
            "timeMillis" to record.time.toEpochMilli(),
        )
    }
}

package com.opennutritracker.ont.opennutritracker

import android.content.Context
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.time.TimeRangeFilter
import java.time.Instant
import java.time.ZoneId

/**
 * Fork-only reader for daily step totals from Health Connect.
 *
 * Kept apart from [HealthConnectWorkoutReader] so upstream's workout imports
 * and the extra `READ_STEPS` permission stay easy to separate at merge time.
 * Uses aggregate() without a data-origin filter: Health Connect deduplicates
 * overlapping step sources itself, and unfiltered reads include on-device step
 * counting where Android provides it. Nothing is written back.
 */
object HealthConnectStepsReader {

    /** The single read grant this screen asks for on a user tap. */
    val readPermission: String = HealthPermission.getReadPermission(StepsRecord::class)

    /**
     * Whether the step read grant is already held. The permission dialog is
     * only launched when this is false, so a repeat tap reads without asking
     * again.
     */
    suspend fun hasReadPermission(context: Context): Boolean =
        HealthConnectClient.getOrCreate(context)
            .permissionController
            .getGrantedPermissions()
            .contains(readPermission)

    /**
     * Daily step totals for the local calendar days intersecting
     * `[fromMillis, toMillis)`, as `[start-of-day millis, steps]` pairs.
     *
     * A day with no records or no step source reports 0 rather than failing,
     * matching Health Connect's null aggregate result. Empty or reversed ranges
     * return an empty list. Local midnight is computed per day so DST changes
     * do not shift the day buckets.
     */
    suspend fun readDailySteps(
        context: Context,
        fromMillis: Long,
        toMillis: Long,
    ): List<List<Long>> {
        if (toMillis <= fromMillis) return emptyList()

        val client = HealthConnectClient.getOrCreate(context)
        val zone = ZoneId.systemDefault()
        val days = mutableListOf<List<Long>>()
        var date = Instant.ofEpochMilli(fromMillis).atZone(zone).toLocalDate()

        while (true) {
            val dayStart = date.atStartOfDay(zone).toInstant().toEpochMilli()
            if (dayStart >= toMillis) break

            val dayEnd = date.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
            val queryStart = maxOf(dayStart, fromMillis)
            val queryEnd = minOf(dayEnd, toMillis)
            if (queryEnd > queryStart) {
                val response = client.aggregate(
                    AggregateRequest(
                        metrics = setOf(StepsRecord.COUNT_TOTAL),
                        timeRangeFilter = TimeRangeFilter.between(
                            Instant.ofEpochMilli(queryStart),
                            Instant.ofEpochMilli(queryEnd),
                        ),
                    ),
                )
                val steps = response[StepsRecord.COUNT_TOTAL] ?: 0L
                days.add(listOf(dayStart, steps))
            }
            date = date.plusDays(1)
        }

        return days
    }
}

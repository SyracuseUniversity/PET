package com.atakmap.android.lingualinkledger.plugin;

import android.content.Context;
import android.content.SharedPreferences;

import com.atakmap.android.maps.MapView;

import java.util.Date;

/**
 * Reads the gateway's settings from ATAK's default preferences: the file a
 * connection package's .pref writes its com.atakmap.app_preferences block
 * to (PreferenceControl's DEFAULT_PREFERENCES_NAME, ATAK's package name and
 * "_preferences"; Corrections 3.25). Read on every call, so a newly
 * imported package needs no restart. GatewaySettings judges the values.
 * This phone's key is saved here by Settings (D85, a), never by a package.
 */
final class GatewayPrefs {

    /** Stands for a value a .pref imported as another type: never usable. */
    private static final String NOT_TEXT = "(not text)";

    private GatewayPrefs() {
    }

    static GatewaySettings read() {
        SharedPreferences prefs = prefs();
        if (prefs == null)
            return GatewaySettings.of(null, null, null, new Date());
        return GatewaySettings.of(text(prefs, GatewaySettings.PREF_ADDRESS),
                text(prefs, GatewaySettings.PREF_KEY), text(prefs, GatewaySettings.PREF_CA), new Date());
    }

    /**
     * Keeps this phone's key in ATAK's private preferences (D85, a), only
     * if it is usable; true if kept.
     */
    static boolean saveKey(String key) {
        SharedPreferences prefs = prefs();
        if (prefs == null || GatewaySettings.keyProblem(key) != null)
            return false;
        return prefs.edit().putString(GatewaySettings.PREF_KEY, key.trim()).commit();
    }

    static boolean removeKey() {
        SharedPreferences prefs = prefs();
        return prefs != null && prefs.edit().remove(GatewaySettings.PREF_KEY).commit();
    }

    /** ATAK's default preferences, private to ATAK's app; null while ATAK is closing. */
    private static SharedPreferences prefs() {
        MapView mapView = MapView.getMapView();
        if (mapView == null)
            return null;
        Context atak = mapView.getContext();
        return atak.getSharedPreferences(atak.getPackageName() + "_preferences", Context.MODE_PRIVATE);
    }

    private static String text(SharedPreferences prefs, String key) {
        try {
            return prefs.getString(key, null);
        } catch (ClassCastException e) {
            return NOT_TEXT;
        }
    }
}

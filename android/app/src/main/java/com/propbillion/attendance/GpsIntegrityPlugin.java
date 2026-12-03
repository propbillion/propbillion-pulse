package com.propbillion.attendance;

import android.location.Location;
import android.location.LocationManager;
import android.os.Build;
import android.provider.Settings;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

/**
 * GpsIntegrity - Phase 5 (Anti-Fake GPS) native signal.
 *
 * Exposes to the WebView (index.html) what Android actually knows about
 * mock-location state, which JS alone cannot see reliably:
 *   - Location.isFromMockProvider() on the last fix (API 18+; this is the
 *     signal GPS-spoofing apps cannot fake without root)
 *   - whether a "mock location app" is currently set in Developer Options
 *     (Settings.Secure ALLOW_MOCK_LOCATION on API < 23; on API 23+ this is
 *     per-app via AppOpsManager and is best-effort only)
 *   - basic device/dev-options signals (ADB/developer options enabled)
 *
 * This is ONE signal among several the brief asks for (impossible travel
 * speed, GPS-accuracy anomalies, location jumps are better computed
 * server-side where you have a time series of punches to compare against -
 * this plugin intentionally does not try to compute those from a single
 * native call, since a single point in time cannot show a "jump").
 *
 * Usage from index.html (after Capacitor.Plugins wiring):
 *   const { GpsIntegrity } = Capacitor.Plugins;
 *   const r = await GpsIntegrity.checkLastFix({ lat, lng, accuracy, time });
 *   // r.mockProvider -> boolean, r.riskFlags -> string[]
 */
@CapacitorPlugin(name = "GpsIntegrity")
public class GpsIntegrityPlugin extends Plugin {

    @PluginMethod
    public void checkLastFix(PluginCall call) {
        JSObject ret = new JSObject();
        java.util.List<String> flags = new java.util.ArrayList<>();
        boolean mockProvider = false;

        try {
            LocationManager lm = (LocationManager) getContext()
                    .getSystemService(android.content.Context.LOCATION_SERVICE);
            Location last = null;
            for (String provider : lm.getAllProviders()) {
                try {
                    Location l = lm.getLastKnownLocation(provider);
                    if (l != null && (last == null || l.getTime() > last.getTime())) {
                        last = l;
                    }
                } catch (SecurityException ignored) {
                    // permission not granted for this provider; skip
                }
            }
            if (last != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.JELLY_BEAN_MR2) {
                mockProvider = last.isFromMockProvider();
                if (mockProvider) flags.add("MOCK_PROVIDER_FLAG");
            }
        } catch (Exception e) {
            flags.add("LOCATION_CHECK_ERROR:" + e.getMessage());
        }

        // Legacy global mock-location toggle (API < 23). On API 23+, Android
        // moved this to per-app AppOpsManager and there is no reliable public
        // API to read "is some app set as mock location app" - mockProvider
        // above is the authoritative signal on modern Android.
        try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
                int allowMock = Settings.Secure.getInt(
                        getContext().getContentResolver(),
                        Settings.Secure.ALLOW_MOCK_LOCATION, 0);
                if (allowMock == 1) flags.add("LEGACY_MOCK_LOCATION_SETTING_ON");
            }
        } catch (Exception ignored) {}

        boolean devOptionsOn = Settings.Secure.getInt(
                getContext().getContentResolver(),
                Settings.Secure.DEVELOPMENT_SETTINGS_ENABLED, 0) == 1;
        if (devOptionsOn) flags.add("DEVELOPER_OPTIONS_ENABLED");

        ret.put("mockProvider", mockProvider);
        ret.put("developerOptionsEnabled", devOptionsOn);
        ret.put("riskFlags", new org.json.JSONArray(flags));
        call.resolve(ret);
    }
}

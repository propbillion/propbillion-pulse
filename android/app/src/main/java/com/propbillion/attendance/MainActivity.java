package com.propbillion.attendance;

import android.location.LocationManager;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.view.WindowManager;

import com.getcapacitor.BridgeActivity;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;

/**
 * PropBillion Pulse - MainActivity
 *
 * Responsibilities added for Phase 5 / Phase 7 of the Pulse Android brief:
 *  1. FLAG_SECURE on every sensitive screen (payroll, attendance, admin) -
 *     blocks screenshots + screen recording + hides content from the
 *     recent-apps app switcher thumbnail. Applied app-wide here since the
 *     whole Pulse app is sensitive HR/payroll data; if a future screen is
 *     explicitly non-sensitive, clear the flag there instead.
 *  2. Mock-location / fake-GPS signal exposed to the WebView via the
 *     GpsIntegrity Capacitor plugin (see GpsIntegrityPlugin.java) so
 *     index.html's existing "FAKE GPS" flag logic has a real signal to
 *     check instead of trusting raw navigator.geolocation alone.
 *
 * NOTE: FLAG_SECURE and mock-location checks are a deterrent layer, not an
 * absolute guarantee - a rooted device or a second physical camera filming
 * the screen defeats screenshot protection, and GPS integrity checks are a
 * risk signal, not proof of fraud. Server-side validation (duplicate
 * attendance windows, impossible travel speed, etc.) must remain the
 * authoritative check - this class only supplies the client-side signal.
 */
public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        // Register our custom plugin BEFORE super.onCreate() per Capacitor docs.
        registerPlugin(GpsIntegrityPlugin.class);
        super.onCreate(savedInstanceState);

        // Phase 7: screenshot / screen-recording protection across the
        // whole app (payroll, attendance, whistleblower, admin screens all
        // live inside this one WebView-backed Activity).
        getWindow().setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE
        );
    }
}

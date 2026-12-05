package com.lastshift.ads;

import android.app.Activity;
import android.util.Log;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.FileWriter;

import com.startapp.sdk.adsbase.Ad;
import com.startapp.sdk.adsbase.StartAppAd;
import com.startapp.sdk.adsbase.StartAppSDK;
import com.startapp.sdk.adsbase.adlisteners.AdDisplayListener;
import com.startapp.sdk.adsbase.adlisteners.AdEventListener;
import com.startapp.sdk.adsbase.adlisteners.VideoListener;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Collections;
import java.util.Set;

/**
 * One rewarded video, shown only when the game asks for it and only after the player agreed in the game.
 * Godot side (scripts/ads.gd): load_and_show(), set_consent(bool), signal finished(rewarded: bool).
 */
public class StartioRewarded extends GodotPlugin {
    private static final String APP_ID = "211405004";   // Start.io portal App ID of "Last Shift"

    private boolean initialised = false;
    private boolean consent = false;
    private boolean rewarded = false;
    private boolean answered = false;
    private boolean testAds = false;

    public StartioRewarded(Godot godot) {
        super(godot);
        final Thread.UncaughtExceptionHandler previous = Thread.getDefaultUncaughtExceptionHandler();
        Thread.setDefaultUncaughtExceptionHandler((thread, error) -> {
            trace("CRASH " + Log.getStackTraceString(error).replace('\n', ' ').substring(0, Math.min(700, Log.getStackTraceString(error).length())));
            if (previous != null) {
                previous.uncaughtException(thread, error);
            }
        });
    }

    private File traceFile() {
        Activity activity = getActivity();
        return activity == null ? null : new File(activity.getFilesDir(), "ads_trace.txt");
    }

    /** A few lines about what the ad code did, so a crash can be explained on the next start. */
    private void trace(String line) {
        try {
            File f = traceFile();
            if (f != null) {
                FileWriter w = new FileWriter(f, true);
                w.write(new java.text.SimpleDateFormat("HH:mm:ss.SSS", java.util.Locale.US).format(new java.util.Date()) + " [java] " + line + "\n");
                w.close();
            }
        } catch (Throwable ignored) {
        }
    }

    @UsedByGodot
    public String last_trace() {
        try {
            File f = traceFile();
            if (f == null || !f.exists()) {
                return "";
            }
            BufferedReader r = new BufferedReader(new FileReader(f));
            java.util.ArrayList<String> lines = new java.util.ArrayList<>();
            String l;
            while ((l = r.readLine()) != null) {
                lines.add(l);
            }
            r.close();
            StringBuilder out = new StringBuilder();
            for (int i = Math.max(0, lines.size() - 14); i < lines.size(); i++) {
                out.append(lines.get(i)).append('\n');
            }
            return out.toString();
        } catch (Throwable t) {
            return "";
        }
    }

    @UsedByGodot
    public void clear_trace() {
        File f = traceFile();
        if (f != null) {
            f.delete();
        }
    }

    @Override
    public String getPluginName() {
        return "StartioRewarded";
    }

    @Override
    public Set<SignalInfo> getPluginSignals() {
        return Collections.singleton(new SignalInfo("finished", Boolean.class));
    }

    private void answer(boolean ok) {
        if (answered) {
            return;
        }
        answered = true;
        emitSignal("finished", ok);
    }

    /** Test ads show that the integration works; they earn nothing. */
    @UsedByGodot
    public void set_test(boolean on) {
        testAds = on;
        trace("test ads " + on);
    }

    @UsedByGodot
    public void set_consent(boolean agreed) {
        consent = agreed;
        Activity activity = getActivity();
        if (initialised && activity != null) {
            StartAppSDK.setUserConsent(activity, "pas", System.currentTimeMillis(), agreed);
        }
    }

    @UsedByGodot
    public void load_and_show() {
        final Activity activity = getActivity();
        answered = false;
        rewarded = false;
        trace("request: consent=" + consent + " test=" + testAds + " android=" + android.os.Build.VERSION.SDK_INT + " device=" + android.os.Build.MODEL);
        if (activity == null || !consent) {
            answer(false);
            return;
        }
        activity.runOnUiThread(() -> {
            try {
                if (!initialised) {
                    trace("init");
                    StartAppSDK.init(activity, APP_ID, false);   // false: no automatic return ads
                    StartAppAd.disableSplash();
                    StartAppSDK.setUserConsent(activity, "pas", System.currentTimeMillis(), true);
                    initialised = true;
                    trace("init done");
                }
                StartAppSDK.setTestAdsEnabled(testAds);
                final StartAppAd ad = new StartAppAd(activity);
                ad.setVideoListener(new VideoListener() {
                    @Override
                    public void onVideoCompleted() {
                        rewarded = true;
                    }
                });
                ad.loadAd(StartAppAd.AdMode.REWARDED_VIDEO, new AdEventListener() {
                    @Override
                    public void onReceiveAd(Ad received) {
                        trace("ad received, showing it");
                        ad.showAd(new AdDisplayListener() {
                            @Override public void adHidden(Ad a) { trace("hidden rewarded=" + rewarded); answer(rewarded); }
                            @Override public void adDisplayed(Ad a) { trace("displayed"); }
                            @Override public void adClicked(Ad a) { }
                            @Override public void adNotDisplayed(Ad a) { trace("not displayed"); answer(false); }
                        });
                    }

                    @Override
                    public void onFailedToReceiveAd(Ad failed) {
                        trace("NO AD: " + (failed == null ? "no details" : failed.getErrorMessage()));
                        answer(false);
                    }
                });
            } catch (Throwable t) {
                trace("exception " + t);
                answer(false);
            }
        });
    }
}

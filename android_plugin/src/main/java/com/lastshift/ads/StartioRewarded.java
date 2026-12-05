package com.lastshift.ads;

import android.app.Activity;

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

    public StartioRewarded(Godot godot) {
        super(godot);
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
        if (activity == null || !consent) {
            answer(false);
            return;
        }
        activity.runOnUiThread(() -> {
            try {
                if (!initialised) {
                    StartAppSDK.init(activity, APP_ID, false);   // false: no automatic return ads
                    StartAppAd.disableSplash();
                    StartAppSDK.setUserConsent(activity, "pas", System.currentTimeMillis(), true);
                    initialised = true;
                }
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
                        ad.showAd(new AdDisplayListener() {
                            @Override public void adHidden(Ad a) { answer(rewarded); }
                            @Override public void adDisplayed(Ad a) { }
                            @Override public void adClicked(Ad a) { }
                            @Override public void adNotDisplayed(Ad a) { answer(false); }
                        });
                    }

                    @Override
                    public void onFailedToReceiveAd(Ad failed) {
                        answer(false);
                    }
                });
            } catch (Throwable t) {
                answer(false);
            }
        });
    }
}

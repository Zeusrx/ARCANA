package com.arcana.app;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.BatteryManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.util.Base64;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.TextView;

import java.io.BufferedReader;
import java.io.ByteArrayOutputStream;
import java.io.InputStreamReader;

public class MainActivity extends Activity {

    private WebView web;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private boolean watching = false;
    private boolean armed = true;
    private TextView popup;
    private WindowManager wm;

    private final Runnable cekSuhu = new Runnable() {
        @Override
        public void run() {
            if (!watching) return;
            float suhu = suhuBaterai();
            if (suhu >= 47.0f && armed) {
                armed = false;
                tampilPopup(suhu);
            } else if (suhu <= 45.5f) {
                armed = true;
            }
            handler.postDelayed(this, 3000);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        if (Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(this)) {
            Intent i = new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:" + getPackageName()));
            startActivity(i);
        }

        web = new WebView(this);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(true);
        web.setWebViewClient(new WebViewClient());
        web.addJavascriptInterface(new Bridge(), "Android");
        web.loadUrl("file:///android_asset/index.html");

        setContentView(web);
    }

    @Override
    protected void onResume() {
        super.onResume();
        // Balik ke Arcana = keluar game, pemantau mati
        watching = false;
        handler.removeCallbacks(cekSuhu);
        sembunyiPopup();
    }

    private float suhuBaterai() {
        Intent i = registerReceiver(null,
                new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        if (i == null) return 0;
        int t = i.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0);
        return t / 10.0f;
    }

    private void tampilPopup(float suhu) {
        if (Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(this)) return;
        sembunyiPopup();

        popup = new TextView(this);
        popup.setText("🌡 " + String.format("%.1f", suhu) + "°C");
        popup.setTextColor(Color.WHITE);
        popup.setTextSize(14);
        popup.setPadding(36, 14, 36, 14);

        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0xCCB3261E);
        bg.setCornerRadius(60);
        popup.setBackground(bg);

        int type = Build.VERSION.SDK_INT >= 26
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;

        WindowManager.LayoutParams p = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
                PixelFormat.TRANSLUCENT);
        // Atas, agak ke kiri dari tengah: celah antara daftar tim dan compass
        p.gravity = Gravity.TOP | Gravity.START;
        p.x = 420;
        p.y = 24;

        wm = (WindowManager) getSystemService(Context.WINDOW_SERVICE);
        wm.addView(popup, p);
        handler.postDelayed(this::sembunyiPopup, 4000);
    }

    private void sembunyiPopup() {
        if (popup != null && wm != null) {
            try { wm.removeView(popup); } catch (Exception ignored) {}
            popup = null;
        }
    }

    public class Bridge {

        @JavascriptInterface
        public String execRoot(String cmd) {
            StringBuilder out = new StringBuilder();
            try {
                Process p = Runtime.getRuntime().exec(new String[]{"su", "-c", cmd});
                BufferedReader r = new BufferedReader(
                        new InputStreamReader(p.getInputStream()));
                String line;
                while ((line = r.readLine()) != null) {
                    out.append(line).append("\n");
                }
                p.waitFor();
            } catch (Exception e) {
                return "ERROR: " + e.getMessage();
            }
            return out.toString().trim();
        }

        @JavascriptInterface
        public String getAppIcon(String pkg) {
            try {
                Drawable d = getPackageManager().getApplicationIcon(pkg);
                Bitmap b;
                if (d instanceof BitmapDrawable) {
                    b = ((BitmapDrawable) d).getBitmap();
                } else {
                    b = Bitmap.createBitmap(192, 192, Bitmap.Config.ARGB_8888);
                    Canvas c = new Canvas(b);
                    d.setBounds(0, 0, 192, 192);
                    d.draw(c);
                }
                ByteArrayOutputStream stream = new ByteArrayOutputStream();
                b.compress(Bitmap.CompressFormat.PNG, 100, stream);
                return Base64.encodeToString(stream.toByteArray(), Base64.NO_WRAP);
            } catch (Exception e) {
                return "";
            }
        }

        @JavascriptInterface
        public void launchApp(String pkg) {
            try {
                Intent i = getPackageManager().getLaunchIntentForPackage(pkg);
                if (i != null) {
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    startActivity(i);
                    // Pencet PLAY = pemantau suhu mulai kerja
                    watching = true;
                    armed = true;
                    handler.removeCallbacks(cekSuhu);
                    handler.postDelayed(cekSuhu, 3000);
                }
            } catch (Exception e) {
                // game tidak ketemu, diamkan saja
            }
        }
    }
}

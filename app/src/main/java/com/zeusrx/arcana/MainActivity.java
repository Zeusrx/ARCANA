package com.zeusrx.arcana;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.ApplicationInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.graphics.drawable.AdaptiveIconDrawable;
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
import android.view.Window;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.TextView;

import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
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

        requestWindowFeature(Window.FEATURE_NO_TITLE);
        getWindow().setFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN,
                WindowManager.LayoutParams.FLAG_FULLSCREEN);
        if (Build.VERSION.SDK_INT >= 28) {
            WindowManager.LayoutParams lp = getWindow().getAttributes();
            lp.layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_NEVER;
            getWindow().setAttributes(lp);
        }

        salinProfile();

        web = new WebView(this);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(true);
        web.setWebViewClient(new WebViewClient());
        web.addJavascriptInterface(new Bridge(), "Android");
        web.addJavascriptInterface(new KsuBridge(), "ksu");
        web.loadUrl("file:///android_asset/index.html");

        setContentView(web);
        layarFull();
    }

    private void layarFull() {
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) layarFull();
    }

    private void salinProfile() {
        try {
            InputStream in = getAssets().open("profile.sh");
            File tujuan = new File(getFilesDir(), "profile.sh");
            FileOutputStream out = new FileOutputStream(tujuan);
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) {
                out.write(buf, 0, n);
            }
            out.close();
            in.close();
            tujuan.setExecutable(true, false);
        } catch (Exception e) {
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        watching = false;
        handler.removeCallbacks(cekSuhu);
        sembunyiPopup();
        layarFull();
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

    public class KsuBridge {
        @JavascriptInterface
        public void exec(final String cmd, String options, final String callbackId) {
            new Thread(new Runnable() {
                @Override
                public void run() {
                    int errno = 0;
                    StringBuilder out = new StringBuilder();
                    StringBuilder err = new StringBuilder();
                    try {
                        Process p = Runtime.getRuntime().exec(new String[]{"su", "-c", cmd});
                        BufferedReader r = new BufferedReader(
                                new InputStreamReader(p.getInputStream()));
                        String line;
                        while ((line = r.readLine()) != null) {
                            out.append(line).append("\n");
                        }
                        BufferedReader re = new BufferedReader(
                                new InputStreamReader(p.getErrorStream()));
                        while ((line = re.readLine()) != null) {
                            err.append(line).append("\n");
                        }
                        errno = p.waitFor();
                    } catch (Exception e) {
                        errno = 1;
                        err.append(e.getMessage());
                    }
                    final String js = callbackId + "(" + errno + ","
                            + JSONObject.quote(out.toString()) + ","
                            + JSONObject.quote(err.toString()) + ")";
                    handler.post(new Runnable() {
                        @Override
                        public void run() {
                            web.evaluateJavascript(js, null);
                        }
                    });
                }
            }).start();
        }
    }

    public class Bridge {

        @JavascriptInterface
        public void startWatch() {
            if (Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(MainActivity.this)) {
                Intent izin = new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        Uri.parse("package:" + getPackageName()));
                startActivity(izin);
                return;
            }
            watching = true;
            armed = true;
            handler.removeCallbacks(cekSuhu);
            handler.postDelayed(cekSuhu, 3000);
        }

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
                Drawable d = null;
                try {
                    ApplicationInfo info = getPackageManager().getApplicationInfo(pkg, 0);
                    d = info.loadIcon(getPackageManager());
                } catch (Exception e) {
                }
                if (d == null) {
                    d = getPackageManager().getApplicationIcon(pkg);
                }

                Bitmap b = Bitmap.createBitmap(192, 192, Bitmap.Config.ARGB_8888);
                Canvas c = new Canvas(b);

                if (Build.VERSION.SDK_INT >= 26 && d instanceof AdaptiveIconDrawable) {
                    AdaptiveIconDrawable ad = (AdaptiveIconDrawable) d;
                    Drawable bg = ad.getBackground();
                    Drawable fg = ad.getForeground();
                    if (bg != null) {
                        bg.setBounds(0, 0, 192, 192);
                        bg.draw(c);
                    }
                    if (fg != null) {
                        int inset = Math.round(192 * 0.18f);
                        fg.setBounds(-inset, -inset, 192 + inset, 192 + inset);
                        fg.draw(c);
                    }
                } else {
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
                startWatch();
                Intent i = getPackageManager().getLaunchIntentForPackage(pkg);
                if (i != null) {
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    startActivity(i);
                }
            } catch (Exception e) {
            }
        }
    }
}

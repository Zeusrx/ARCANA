package com.zeusrx.arcana;

import android.app.Activity;
import android.os.Bundle;
import android.view.View;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import org.json.JSONObject;
import java.io.BufferedReader;
import java.io.InputStream;
import java.io.InputStreamReader;

public class MainActivity extends Activity {

    private WebView webView;

    public class KsuBridge {
        @JavascriptInterface
        public void exec(String cmd, String options, String callback) {
            new Thread(() -> {
                int errno = 0;
                StringBuilder out = new StringBuilder();
                StringBuilder err = new StringBuilder();
                try {
                    Process p = Runtime.getRuntime().exec(new String[]{"su", "-c", cmd});

                    // stdout dan stderr dibaca barengan,
                    // kalau cuma satu, proses bisa nyangkut
                    Thread tOut = new Thread(() -> baca(p.getInputStream(), out));
                    Thread tErr = new Thread(() -> baca(p.getErrorStream(), err));
                    tOut.start();
                    tErr.start();
                    errno = p.waitFor();
                    tOut.join();
                    tErr.join();
                } catch (Exception e) {
                    errno = 1;
                    err.append(e.getMessage());
                }
                String js = "window[" + JSONObject.quote(callback) + "](" + errno + ","
                        + JSONObject.quote(out.toString()) + ","
                        + JSONObject.quote(err.toString()) + ")";
                runOnUiThread(() -> webView.evaluateJavascript(js, null));
            }).start();
        }

        private void baca(InputStream in, StringBuilder sb) {
            try {
                BufferedReader r = new BufferedReader(new InputStreamReader(in));
                String line;
                while ((line = r.readLine()) != null) {
                    synchronized (sb) { sb.append(line).append("\n"); }
                }
            } catch (Exception e) {}
        }

        @JavascriptInterface
        public void toast(String msg) {
            runOnUiThread(() -> android.widget.Toast.makeText(
                    MainActivity.this, msg, android.widget.Toast.LENGTH_SHORT).show());
        }
    }

    private void pasangImmersive() {
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                | View.SYSTEM_UI_FLAG_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        // profile.sh selalu ditimpa ulang dari assets,
        // jadi update script langsung nerap tanpa hapus data
        try {
            InputStream in = getAssets().open("profile.sh");
            java.io.File out = new java.io.File(getFilesDir(), "profile.sh");
            java.io.FileOutputStream fos = new java.io.FileOutputStream(out);
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) { fos.write(buf, 0, n); }
            fos.close();
            in.close();
            out.setExecutable(true, false);
        } catch (Exception e) {}

        webView = new WebView(this);
        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setAllowFileAccess(true);
        settings.setUseWideViewPort(true);
        settings.setLoadWithOverviewMode(true);
        settings.setMediaPlaybackRequiresUserGesture(false);

        webView.addJavascriptInterface(new KsuBridge(), "ksu");
        webView.setWebViewClient(new WebViewClient());
        webView.loadUrl("file:///android_asset/index.html");

        setContentView(webView);
        getWindow().setStatusBarColor(0xFF000000);
        getWindow().setNavigationBarColor(0xFF000000);
        // layar nggak mati sendiri selama Arcana kebuka
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        pasangImmersive();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        // balik dari game atau notif, immersive dipasang lagi
        if (hasFocus) pasangImmersive();
    }

    @Override
    public void onBackPressed() {
        if (webView != null && webView.canGoBack()) {
            webView.goBack();
        } else {
            super.onBackPressed();
        }
    }
}

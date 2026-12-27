package com.zeusrx.arcana;

import android.app.Activity;
import android.os.Bundle;
import android.webkit.JavascriptInterface;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import org.json.JSONObject;
import java.io.BufferedReader;
import java.io.InputStreamReader;

public class MainActivity extends Activity {

    private WebView webView;

    public class KsuBridge {
        @JavascriptInterface
        public void exec(String cmd, String options, String callback) {
            new Thread(() -> {
                int errno = 0;
                StringBuilder out = new StringBuilder();
                try {
                    Process p = Runtime.getRuntime().exec(new String[]{"su", "-c", cmd});
                    BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()));
                    String line;
                    while ((line = r.readLine()) != null) out.append(line).append("\n");
                    errno = p.waitFor();
                } catch (Exception e) {
                    errno = 1;
                    out.append(e.getMessage());
                }
                String js = "window[" + JSONObject.quote(callback) + "](" + errno + ","
                        + JSONObject.quote(out.toString()) + ",\"\")";
                runOnUiThread(() -> webView.evaluateJavascript(js, null));
            }).start();
        }

        @JavascriptInterface
        public void toast(String msg) {
            runOnUiThread(() -> android.widget.Toast.makeText(
                    MainActivity.this, msg, android.widget.Toast.LENGTH_SHORT).show());
        }
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
                try {
            java.io.InputStream in = getAssets().open("profile.sh");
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

        webView.addJavascriptInterface(new KsuBridge(), "ksu");
        webView.setWebViewClient(new WebViewClient());
        webView.loadUrl("file:///android_asset/index.html");

        setContentView(webView);
        getWindow().setStatusBarColor(0xFF000000);
getWindow().setNavigationBarColor(0xFF000000);
 getWindow().getDecorView().setSystemUiVisibility(5894);       
//getWindow().getDecorView().setSystemUiVisibility(android.view.View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | http://android.view.View.SYSTEM_UI_FLAG_FULLSCREEN | http://android.view.View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | http://android.view.View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | http://android.view.View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION | http://android.view.View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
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

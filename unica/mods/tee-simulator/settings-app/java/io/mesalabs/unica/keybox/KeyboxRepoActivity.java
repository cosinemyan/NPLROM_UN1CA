/* Copyright (c) 2026 Rezoss
 * SPDX-License-Identifier: GPL-3.0-or-later */
package io.mesalabs.unica.keybox;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.webkit.*;
import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;

/**
 * Embeds the T.A.K.R. keybox repository using its documented iframe protocol (handshake →
 * handshake_ack → download{url}). The user browses and passes the site's own bot challenge here.
 * Deliberately a separate WebView with NO JavaScript interface: a remote site must never share a
 * WebView with RomBridge. The local host page hands the download link back by navigating to a
 * sentinel URL, which shouldOverrideUrlLoading turns into the activity result.
 */
public final class KeyboxRepoActivity extends Activity {
    static final String EXTRA_URL = "url", EXTRA_ERROR = "error";
    private static final String HOST = "teesim-repo.local", LOCAL = "https://" + HOST;
    private static final String PAGE =
        "<!DOCTYPE html><html><head><meta charset=\"utf-8\">" +
        "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1,viewport-fit=cover\">" +
        "<style>html,body{margin:0;height:100%;background:#090a11}iframe{border:0;width:100%;height:100%;display:block}</style>" +
        "</head><body><iframe id=\"repo\" src=\"" + KeyboxRepo.ORIGIN + "/\" allow=\"clipboard-write\"></iframe>" +
        "<script src=\"/host.js\"></script></body></html>";
    private static final String SCRIPT =
        "const REPO=" + org.json.JSONObject.quote(KeyboxRepo.ORIGIN) + ",frame=document.getElementById('repo');let timer=null;\n" +
        "function shake(){if(frame.contentWindow)frame.contentWindow.postMessage({type:'handshake'},REPO);}\n" +
        "frame.addEventListener('load',()=>{clearInterval(timer);shake();timer=setInterval(shake,500);});\n" +
        "addEventListener('message',e=>{\n" +
        " if(e.origin!==REPO||e.source!==frame.contentWindow)return;const m=e.data||{};\n" +
        " if(m.type==='handshake_ack'){clearInterval(timer);timer=null;}\n" +
        " else if(m.type==='download'&&typeof m.url==='string'&&m.url.length<2048)location.href='" + LOCAL + "/done?url='+encodeURIComponent(m.url);\n" +
        " else if(m.type==='error')location.href='" + LOCAL + "/fail';\n" +
        "});\n";
    private WebView web;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        web = new WebView(this);
        setContentView(web);
        web.setOnApplyWindowInsetsListener((v, insets) -> {
            android.graphics.Insets b = insets.getInsets(android.view.WindowInsets.Type.systemBars() | android.view.WindowInsets.Type.displayCutout());
            v.setPadding(b.left, b.top, b.right, b.bottom); return insets;
        });
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true); // the repository keeps its theme/locale in localStorage
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        s.setSupportMultipleWindows(false);
        s.setJavaScriptCanOpenWindowsAutomatically(false);
        CookieManager.getInstance().setAcceptThirdPartyCookies(web, true); // bot challenge inside the iframe
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                if (r.isForMainFrame() && "https".equals(u.getScheme()) && HOST.equals(u.getHost())) {
                    if ("/done".equals(u.getPath())) {
                        String url = u.getQueryParameter("url");
                        if (url != null && !url.isEmpty()) { finishWith(RESULT_OK, new Intent().putExtra(EXTRA_URL, url)); return true; }
                    }
                    if ("/fail".equals(u.getPath()))
                        finishWith(RESULT_CANCELED, new Intent().putExtra(EXTRA_ERROR, "The repository could not serve that keybox"));
                    return true;
                }
                // The host page stays put: ads, share links and window.open never replace it.
                // Navigation inside the repository iframe is the site's own business.
                return r.isForMainFrame();
            }
            @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                if (!HOST.equals(u.getHost())) return null;
                if (!"GET".equals(r.getMethod()) || !"https".equals(u.getScheme())) return blocked();
                String path = u.getPath();
                if ("/".equals(path) || "/index.html".equals(path)) return local("text/html", PAGE);
                if ("/host.js".equals(path)) return local("text/javascript", SCRIPT);
                return blocked();
            }
        });
        getOnBackInvokedDispatcher().registerOnBackInvokedCallback(0, () -> finishWith(RESULT_CANCELED, null));
        web.loadUrl(LOCAL + "/");
    }

    private void finishWith(int result, Intent data) {
        if (isFinishing()) return;
        setResult(result, data);
        finish();
    }

    private static WebResourceResponse local(String mime, String body) {
        Map<String, String> headers = new HashMap<>();
        headers.put("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; frame-src " + KeyboxRepo.ORIGIN + "; base-uri 'none'; form-action 'none'");
        headers.put("X-Content-Type-Options", "nosniff");
        return new WebResourceResponse(mime, "UTF-8", 200, "OK", headers, new ByteArrayInputStream(body.getBytes(StandardCharsets.UTF_8)));
    }

    private static WebResourceResponse blocked() {
        return new WebResourceResponse("text/plain", "UTF-8", 403, "Blocked", java.util.Collections.emptyMap(), new ByteArrayInputStream(new byte[0]));
    }

    @Override protected void onDestroy() {
        if (web != null) { web.stopLoading(); web.destroy(); }
        super.onDestroy();
    }
}

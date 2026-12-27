/* Plexamp makes every box its own layer, and WebKit goes through all of them on
 * every frame. This adds a style that keeps only the layers something needs. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdlib.h>
#include <webkit2/webkit2.h>

/* React Native Web's own class names: view, text, position: absolute. */
#define PLACED ".r-u8s1d, [style*=\"absolute\"]"
#define PLACED_CHILD "> .r-u8s1d, > [style*=\"absolute\"]"
#define KEEP ".r-gtdqiz, [style*=\"sticky\"], [style*=\"fixed\"], [style*=\"z-index\"]"

static const char *STYLE =
  ":is(.css-g5y9jx, .css-146c3p1):not(" PLACED ", " KEEP "):not(:has(" PLACED_CHILD "))"
  ":not(:is(" PLACED ") ~ *)"
  "{ position: static !important; z-index: auto !important; }";

/* Keep the preload away from programs Plexamp starts, such as the browser. */
__attribute__((constructor)) static void forget_preload(void) { unsetenv("LD_PRELOAD"); }

static void add_style(WebKitWebView *view) {
  WebKitUserContentManager *manager = webkit_web_view_get_user_content_manager(view);
  WebKitUserStyleSheet *sheet = webkit_user_style_sheet_new(
    STYLE, WEBKIT_USER_CONTENT_INJECT_ALL_FRAMES, WEBKIT_USER_STYLE_LEVEL_USER, NULL, NULL);

  webkit_user_content_manager_add_style_sheet(manager, sheet);
  webkit_user_style_sheet_unref(sheet);
}

void webkit_web_view_load_uri(WebKitWebView *view, const gchar *uri) {
  void (*real)(WebKitWebView *, const gchar *) = dlsym(RTLD_NEXT, __func__);
  add_style(view);
  real(view, uri);
}

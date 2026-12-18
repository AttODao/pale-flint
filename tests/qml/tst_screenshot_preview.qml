import QtQuick
import QtTest
import "../../shell/core/ScreenshotPreviewModel.js" as Preview

TestCase {
    id: tc
    name: "ScreenshotPreview"

    function test_show_auto_hide_pause_and_dismiss() {
        let st = Preview.createState();
        compare(st.visible, false);
        compare(Preview.shouldAutoHide(st, 10000), false);

        st = Preview.showPreview(st, "/tmp/shot.png", "region", 1000, 6000);
        compare(st.visible, true);
        compare(st.path, "/tmp/shot.png");
        compare(st.mode, "region");
        compare(st.autoHideMs, 6000);
        compare(Preview.shouldAutoHide(st, 6999), false);
        compare(Preview.shouldAutoHide(st, 7000), true);

        st = Preview.pauseAutoHide(st, true, 5000);
        compare(st.paused, true);
        compare(Preview.shouldAutoHide(st, 20000), false);

        st = Preview.pauseAutoHide(st, false, 10000);
        compare(st.paused, false);
        compare(Preview.shouldAutoHide(st, 15999), false);
        compare(Preview.shouldAutoHide(st, 16000), true);

        st = Preview.dismissPreview(st);
        compare(st.visible, false);
        compare(st.path, "");
    }

    function test_empty_path_stays_hidden() {
        const st = Preview.showPreview(Preview.createState(), "   ", "screen", 1000, 6000);
        compare(st.visible, false);
        compare(st.path, "");
    }

    function test_bottom_inset_above_navbar() {
        compare(Preview.computeToastMarginBottom(52, 16), 68);
        compare(Preview.computeToastMarginBottom(16, 16), 32);
        compare(Preview.computeToastMarginBottom(0, 16), 16);
        compare(Preview.computeToastMarginBottom(52), 68);
    }
}

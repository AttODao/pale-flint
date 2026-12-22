import QtQuick
import QtTest
import "../../shell/core/OskAutoPolicy.js" as Policy

TestCase {
    id: tc
    name: "OskAuto"

    function test_should_auto_show_gating() {
        // Tablet without physical keyboard -> allowed
        verify(Policy.shouldAutoShow(true, true, true, false, ""));
        // Physical keyboard attached + hideOnPhysicalKbd -> suppressed
        verify(!Policy.shouldAutoShow(true, true, true, true, ""));
        // Physical keyboard attached but hideOnPhysicalKbd disabled -> allowed
        verify(Policy.shouldAutoShow(true, true, false, true, ""));
        // Disabled or non-tablet -> suppressed
        verify(!Policy.shouldAutoShow(false, true, true, false, ""));
        verify(!Policy.shouldAutoShow(true, false, true, false, ""));
        // Manual hide override -> suppressed
        verify(!Policy.shouldAutoShow(true, true, true, false, "hide"));
    }

    function test_focus_flicker_debounce_and_timer_expiry() {
        const opts = {
            enabled: true,
            isTabletDevice: true,
            hideOnPhysicalKbd: true,
            hardwareInputAttached: false
        };

        let st = Policy.createState();
        // Focus in -> show immediately
        let res = Policy.onFocusEvent(st, true, 1000, opts);
        compare(res.action, "show");
        verify(!res.startHideTimer);
        st = res.state;
        verify(st.visible);

        // Focus out -> starts debounce timer instead of hiding immediately
        res = Policy.onFocusEvent(st, false, 1200, opts);
        compare(res.action, "none");
        verify(res.startHideTimer);
        st = res.state;
        verify(st.pendingHide);
        verify(st.visible);

        // Rapid focus-in on another text field cancels pending hide with zero flicker
        res = Policy.onFocusEvent(st, true, 1280, opts);
        compare(res.action, "none");
        verify(res.cancelHideTimer);
        verify(!res.startHideTimer);
        st = res.state;
        verify(!st.pendingHide);
        verify(st.visible);

        // Focus out again, then hide timer expires -> hides cleanly
        res = Policy.onFocusEvent(st, false, 2000, opts);
        verify(res.startHideTimer);
        st = res.state;

        const exp = Policy.onHideTimerExpired(st);
        compare(exp.action, "hide");
        verify(!exp.state.visible);
        verify(!exp.state.pendingHide);
    }

    function test_manual_override_respected_until_next_focus_change() {
        const opts = {
            enabled: true,
            isTabletDevice: true,
            hideOnPhysicalKbd: true,
            hardwareInputAttached: false
        };

        let st = Policy.createState();
        st = Policy.onFocusEvent(st, true, 1000, opts).state;
        verify(st.visible);

        // User manually hides OSK -> override recorded
        st = Policy.onManualCommand(st, "hide").state;
        compare(st.manualOverride, "hide");
        verify(!st.visible);
        verify(!Policy.shouldAutoShow(true, true, true, false, st.manualOverride));

        // Next focus-in clears manual override and auto-shows again
        const res = Policy.onFocusEvent(st, true, 2000, opts);
        compare(res.action, "show");
        compare(res.state.manualOverride, "");
        verify(res.state.visible);
    }

    function test_on_suppressed_resets_state_and_requests_hide() {
        const opts = {
            enabled: true,
            isTabletDevice: true,
            hideOnPhysicalKbd: true,
            hardwareInputAttached: false
        };

        let st = Policy.createState();
        st = Policy.onFocusEvent(st, true, 1000, opts).state;
        st = Policy.onFocusEvent(st, false, 1200, opts).state;
        verify(st.pendingHide);
        verify(st.visible);

        const sup = Policy.onSuppressed(st);
        compare(sup.action, "hide");
        verify(!sup.state.focused);
        verify(!sup.state.visible);
        verify(!sup.state.pendingHide);
        compare(sup.state.manualOverride, "");
    }

    function test_backend_resolution_and_external_commands() {
        compare(Policy.normalizeBackend("AUTO"), "auto");
        compare(Policy.normalizeBackend("futaba"), "futaba");
        compare(Policy.normalizeBackend("builtin"), "builtin");
        compare(Policy.normalizeBackend("wvkbd"), "wvkbd");
        compare(Policy.normalizeBackend("squeekboard"), "squeekboard");
        compare(Policy.normalizeBackend("unknown"), "auto");

        compare(Policy.resolveEffectiveBackend("auto", false), "builtin");
        compare(Policy.resolveEffectiveBackend("auto", true), "futaba");
        compare(Policy.resolveEffectiveBackend("futaba", false), "futaba");
        compare(Policy.resolveEffectiveBackend("builtin", true), "builtin");
        compare(Policy.resolveEffectiveBackend("wvkbd", false), "wvkbd");
        compare(Policy.resolveEffectiveBackend("squeekboard", true), "squeekboard");

        verify(Policy.externalBackendCommand("futaba", "toggle") === null);
        verify(Policy.externalBackendCommand("builtin", "show") === null);
        const wvShow = Policy.externalBackendCommand("wvkbd", "show");
        verify(wvShow && wvShow[2].indexOf("wvkbd-mobintl") >= 0);
        verify(wvShow[2].indexOf("USR2") >= 0);
        const wvHide = Policy.externalBackendCommand("wvkbd", "hide");
        verify(wvHide && wvHide[2].indexOf("USR1") >= 0);
        const sqShow = Policy.externalBackendCommand("squeekboard", "show");
        compare(sqShow[0], "busctl");
        compare(sqShow[sqShow.length - 1], "true");
        const sqHide = Policy.externalBackendCommand("squeekboard", "hide");
        compare(sqHide[sqHide.length - 1], "false");
    }

    function test_external_visibility_sync() {
        let st = Policy.createState();
        st = Policy.onFocusEvent(st, true, 1000, {
            enabled: true,
            isTabletDevice: true,
            hideOnPhysicalKbd: true,
            hardwareInputAttached: false
        }).state;
        verify(st.visible);

        // External dismissal while still focused records manualOverride = "hide"
        st = Policy.onExternalVisibilityChanged(st, false).state;
        verify(!st.visible);
        verify(!st.pendingHide);
        compare(st.manualOverride, "hide");

        // External reopen clears manualOverride
        st = Policy.onExternalVisibilityChanged(st, true).state;
        verify(st.visible);
        compare(st.manualOverride, "");

        // External dismissal while unfocused leaves manualOverride empty
        st = Policy.onFocusEvent(st, false, 1500, {}).state;
        st = Policy.onExternalVisibilityChanged(st, false).state;
        verify(!st.visible);
        compare(st.manualOverride, "");
    }
}

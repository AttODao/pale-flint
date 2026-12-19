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
}

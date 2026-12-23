// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/Strings.js" as Strings

TestCase {
    name: "StringsLocaleTests"

    function init() {
        Config.resetToDefaults();
        Config.systemLocale = "";
    }

    function test_enAndJaCatalogKeyParityAndNonEmpty() {
        const enKeys = Strings.keys("en");
        const jaKeys = Strings.keys("ja");
        verify(enKeys.length > 100, "Expected comprehensive localization catalog");
        compare(enKeys, jaKeys);

        for (let i = 0; i < enKeys.length; i++) {
            const k = enKeys[i];
            const enVal = Strings.CATALOG.en[k];
            const jaVal = Strings.CATALOG.ja[k];
            verify(typeof enVal === "string" && enVal.trim().length > 0, "Empty en string for key: " + k);
            verify(typeof jaVal === "string" && jaVal.trim().length > 0, "Empty ja string for key: " + k);
        }
    }

    function test_normalizeAndResolveLocale() {
        compare(Strings.normalizeLocale("en"), "en");
        compare(Strings.normalizeLocale("en_US.UTF-8"), "en");
        compare(Strings.normalizeLocale("ja"), "ja");
        compare(Strings.normalizeLocale("ja_JP.UTF-8"), "ja");
        compare(Strings.normalizeLocale("ja-JP"), "ja");
        compare(Strings.normalizeLocale("auto"), "");
        compare(Strings.normalizeLocale("C"), "");
        compare(Strings.normalizeLocale("POSIX"), "");
        compare(Strings.normalizeLocale(""), "");

        // auto inspects LC_MESSAGES before LANG and defaults to en
        compare(Strings.resolveLocale("auto", "ja_JP.UTF-8", "en_US.UTF-8"), "ja");
        compare(Strings.resolveLocale("auto", "en_US.UTF-8", "ja_JP.UTF-8"), "en");
        compare(Strings.resolveLocale("auto", "", "ja_JP.UTF-8"), "ja");
        compare(Strings.resolveLocale("auto", "C", "ja_JP.UTF-8"), "ja");
        compare(Strings.resolveLocale("auto", "C", "C"), "en");
        compare(Strings.resolveLocale("auto", "", ""), "en");
        compare(Strings.resolveLocale("auto", "fr_FR.UTF-8", "de_DE.UTF-8"), "en");

        // explicit locale overrides env
        compare(Strings.resolveLocale("en", "ja_JP.UTF-8", "ja_JP.UTF-8"), "en");
        compare(Strings.resolveLocale("ja", "en_US.UTF-8", "en_US.UTF-8"), "ja");
    }

    function test_translateFallbackAndInterpolation() {
        compare(Strings.t("cancel", "en"), "Cancel");
        compare(Strings.t("cancel", "ja"), "キャンセル");
        compare(Strings.t("cancel", "fr"), "Cancel");
        compare(Strings.t("sessionLogout", "en"), "Log Out");
        compare(Strings.t("sessionLogoutConfirm", "en"), "Confirm log out");
        compare(Strings.t("sessionLogout", "ja"), "ログアウト");
        compare(Strings.t("sessionLogoutConfirm", "ja"), "ログアウトを確定");
        compare(Strings.t("nonexistent.key.xyz", "ja"), "nonexistent.key.xyz");
        compare(Strings.t("settingsOverridesOnlyLabel", "en", { count: 3 }), "Overrides only (3)");
        compare(Strings.t("settingsOverridesOnlyLabel", "ja", { count: 3 }), "変更済みのみ (3)");
        compare(Strings.COPY.splitViewTitle, Strings.CATALOG.en.splitViewTitle);
    }

    function test_configLocaleReactivity() {
        compare(Config.shell.locale, "auto");
        compare(Config.locale, "en");

        Config.systemLocale = "ja_JP.UTF-8";
        compare(Config.locale, "ja");

        Config.setStateValue("shell.locale", "en");
        compare(Config.locale, "en");

        Config.setStateValue("shell.locale", "ja");
        compare(Config.locale, "ja");

        Config.setStateValue("shell.locale", "auto");
        compare(Config.locale, "ja");

        Config.systemLocale = "en_US.UTF-8";
        compare(Config.locale, "en");
    }
}

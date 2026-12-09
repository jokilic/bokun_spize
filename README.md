![Header](https://raw.githubusercontent.com/jokilic/bokun_spize/main/screenshots/header-wide.png)

- [ ] Ask AI what other data can be used in `contactMessages` Perhaps we can use `fid` so I can directly answer to the user via `ViewMessageSheet` and it will send him a notification with the answer
- [x] Use device-local calendars and notifications, with Europe/Zagreb as the fallback and AI quota timezone
- [ ] Implement anouncement notifications
- [ ] Add simplified info how calories are counted
- [ ] Perhaps anonymous sign-in
- [ ] App purchases
    - [ ] Finish entitlements in RevenueCat - `plus`
    - [ ] Implement way to enter discount properly
    - [ ] Analytics for purchases
- [ ] Update `Readme.md`
- [ ] Forgot password email
- [ ] Check `.env` and `.env.bokun-spize`
- [ ] When finished, analyse every backend logic and make sure rules and similar is implemented properly
- [ ] Test everything by using fresh user for a couple days and see every value in database
- [ ] Firebase App Check
    - [ ] Add the Play App Signing SHA-256
    - [ ] Change PLAY_RECOGNIZED to Required
    - [ ] Optionally change LICENSED to Required
    - [ ] Minimum acceptable device integrity -> Don't explicitly check
    - [ ] The legacy sideloaded APK will then stop working

# Bokun spize 🥗

🥗 **Bokun spize** is a simple fitness app made in **Flutter**. 👨‍💻

It gives you the ability to add your meals, weights and walks into a list. 🍂\
Everything is displayed using a minimalistic design which gives you all info at a glance. 📈\
You can see data by day and keep everything organized. 🗂️

### Bokun spize can be downloaded from [HERE](https://play.google.com/store/apps/details?id=com.josipkilic.bokun_spize).
&nbsp;

![Multi](https://raw.githubusercontent.com/jokilic/bokun_spize/main/screenshots/multi.png)

**Meals** 🥙

Shows a list of your meals.\
It's grouped by day, so you can see everything properly structured.

**Weights** 🧾

Shows a list of your weights.\
You can add your new weight when necessary.\

**Walks** 🐾

Shows a list of your walks.\
Gets values from your phone data.\

**Account** 📈

Set your calorie goals here.\
Add data about yourself and the app will calculate your daily calorie needs.

# Install Reframe on an iPhone from Windows

You need an **iPhone 11 or later, or an iPhone SE from 2020 or later, with iOS 27**. **Settings > General > About** shows both. An iPhone Duo is not supported yet: unfolded, the picture would stand the wrong way.

You also need the cable and about 15 minutes the first time. After that it takes a minute, or happens by itself.

## Once, on the Windows laptop

1. Uninstall iTunes and iCloud if they came from the Microsoft Store. Sideloadly cannot use those.
2. Install iTunes and iCloud from Apple's website. [Sideloadly's page](https://sideloadly.io) links to the right ones.
3. Install [Sideloadly](https://sideloadly.io) and restart the laptop.
4. Connect the iPhone, unlock it and tap **Trust**.

## Get the app file

1. Sign in to GitHub and open the newest green run on `main` under **Actions > CI**.
2. Under **Artifacts**, download the file that ends in `.ipa`. GitHub keeps it for 30 days.

## Install it

1. Open Sideloadly and check that it shows your iPhone.
2. Drag the `.ipa` file into the window.
3. Type your Apple ID and press **Start**. Enter your normal Apple ID password, not an app-specific one, and the code from your iPhone when asked. Some people use a second Apple ID only for this.
4. On the iPhone, open **Settings > General > VPN & Device Management**, tap your Apple ID and tap **Trust** or **Allow & Restart**. The iPhone has to be online for this, and it may restart.
5. Open **Settings > Privacy & Security > Developer Mode**, switch it on and let the iPhone restart. After the restart, unlock it, tap **Enable** or **Turn On** and enter your passcode. The switch only appears once an app has been installed this way.
6. Open Reframe.

## Open it with one press

- **Action button** (iPhone 15 Pro, and every iPhone from the 16 on): open **Settings > Action Button**, swipe to **Shortcut**, tap **Choose a Shortcut** and pick **Open the camera** or **Take a selfie** under Reframe.
- **Back of the iPhone** (also without that button): in the Shortcuts app, make a shortcut with **Open the camera** from Reframe. Then pick it under **Settings > Accessibility > Touch > Back Tap > Double Tap**, at the bottom of the list.
- **Lock Screen:** in the Shortcuts app, make a shortcut with **Open the camera** from Reframe. Hold a finger on the Lock Screen and tap **Customize > Lock Screen**. Take away the button for the flashlight or the camera, tap the plus in its place, and pick **Shortcut** and then yours. Each Lock Screen has its own buttons. Apple's camera still opens with a swipe to the left.
- **Siri:** say "Take a photo with Reframe" or "Take a selfie with Reframe".

Both actions are also in Spotlight and in the Shortcuts app.

## Every 7 days

A free Apple ID signs an app for 7 days. After that it does not open until it is signed again. Settings in Reframe shows the day, and it reminds you in the last two days. For days when nobody opens it, a message comes the evening before. It is quiet and waits in Notification Center, until you tap **Remind me the evening before** in Settings. Your settings stay as long as you use the same Apple ID and leave the bundle ID alone.

- **By itself:** turn on auto refresh for Reframe in Sideloadly. Leave the laptop on and the iPhone on the same Wi-Fi, or plug it in. Wi-Fi needs **Sync with this iPhone over Wi-Fi** switched on in iTunes, and Sideloadly only finds an iPhone whose screen is on. So look on day 5 or 6 whether it worked.
- **By hand:** install the newest `.ipa` again the same way. Do not delete the app first.

## After the first install

Take a friend along and do [the first ten minutes](device-checklist.md#the-first-ten-minutes). They find the worst problems first.

## When something goes wrong

| What you see | What helps |
| --- | --- |
| The install ends with a word about the iOS version | Reframe needs iOS 27. Update under **Settings > General > Software Update**. An iPhone XS, XR or older cannot get it. |
| No device in Sideloadly | Open iTunes with the iPhone connected and unlocked, tap **Trust**, then restart Sideloadly |
| "Untrusted Developer" | Step 4 above |
| "Developer Mode required" | Step 5 above |
| Limit of apps reached | A free Apple ID allows 3 apps installed this way. Delete one. |
| "Not Verified" | The iPhone was offline. Connect it to the internet and tap **Verify App** in the same place as step 4. |
| Reframe opens and closes at once | In **Settings > Privacy & Security > Analytics & Improvements > Analytics Data**, share the newest entry that starts with "Reframe", and note the build number of the `.ipa`. |
| Error `0xe8008024` | Apple refused the signature, for reasons it does not explain. Another Apple ID works for some people. |

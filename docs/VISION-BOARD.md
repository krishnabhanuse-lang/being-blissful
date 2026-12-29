# Vision Board Maker

Students open it from the **Make my vision board** card on Home.

## Switch it on
1. Supabase → SQL Editor → paste `supabase/UPDATE_2026-12-29_vision_boards.sql` → Run. Run `UPDATE_2026-12-14_guest_browsing.sql` first if you have not. New projects use `ALL_IN_ONE_SETUP.sql`, which includes both.
2. Install the new APK.
3. Upload the rebuilt admin site to see the **Vision Board Maker** page.

It starts **free for everyone**.

## Sell it
1. Admin → Courses: create a course such as "Vision Board Maker", set its price and publish it. It can also hold lessons on using a vision board.
2. Admin → Vision Board Maker → tick **Sell the full version**, choose that course and save.

| | Free plan | Full version |
|---|---|---|
| Boards | 1 (you can change this) | 50 |
| View board, affirmations, tick off steps | Yes | Yes |
| PDF, JPG and wallpaper downloads | No | Yes |

Students buy it through the normal cart (Razorpay or bank transfer) and it unlocks as soon as they are enrolled. You can also grant or revoke it under Enrollments. If the course is unpublished or made free, everybody gets full access until it is for sale again.

The board limit is enforced by the database. The download lock is in the app, because files are made on the phone.

**Before publishing on Google Play:** Google requires Play Billing for digital features and content sold inside an app. In India you may offer another system such as Razorpay *alongside* it after enrolling in alternative billing ([Google's rules](https://support.google.com/googleplay/android-developer/answer/10281818), [India programme](https://support.google.com/googleplay/android-developer/answer/13306652)). This also applies to course sales in the app.

## How it works
- **Questions:** `goal_area.dart` holds the question, example and step ideas for each of the six needs and ten special goals.
- **Affirmations:** `affirmations.dart` writes them on the phone from the student's own words. There is no AI service and no running cost. Goals not written in English are quoted as they are. Students can edit every affirmation.
- **Pictures:** drawn by the app (`scene_art.dart`), so there are no photo licences. Students can use their own photos instead.
- **Files:** `board_renderer.dart` draws the preview and the downloads with the same code.
- **Privacy:** only the owner can read a board or its photos. Admins see totals and activity (made, downloaded, deleted), not the contents.

# Payments and enrollment

## Today: manual verification
1. The student opens a locked course → **Unlock course**.
2. They see the price and the course's **payment instructions** (UPI ID / bank details, set per course in `courses.payment_instructions`).
3. They pay outside the app, then submit the **UTR / transaction reference** and a **screenshot**.
   - The screenshot goes to the private `payment-proofs/{student_id}/…` bucket (only that student and admins can read it).
   - The amount is copied from the course **on the server**. Students can't change it.
   - Only one pending request per student per course, and a reference can't be reused.
4. The admin opens **Admin → Payments**, checks the reference against the bank or UPI statement, views the screenshot, and taps **Approve** or **Reject (with a reason)**.
5. **Approve** runs `approve_purchase_request()` → `grant_enrollment()`: it creates or renews the enrollment (with `access_days` if set) and sends a "You're enrolled!" notification. The course unlocks right away in the app.
6. **Reject** sends the reason to the student, who can correct it and submit again.

## Online: Razorpay (live since 9 Dec 2026)
Students add courses to a cart and pay with Razorpay Checkout. The server creates the order (price from the DB),
verifies the signature, and enrolls them automatically. Setup steps: [RAZORPAY-AND-EMAIL-SETUP.md](RAZORPAY-AND-EMAIL-SETUP.md).
Manual verification above remains as the bank-transfer fallback.

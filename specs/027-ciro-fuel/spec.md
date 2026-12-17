# Feature Specification: Ciro Fuel

**Feature Branch**: `027-ciro-fuel`  
**Created**: 2026-12-06  
**Status**: Draft  
**Input**: User description: "Ciro Fuel: let Ciro users manage their cars and drivers and pay for fuel at partner stations from the app. Screens and flows come from the Figma file (screen inventory in `specs/027-ciro-fuel/design/screens.md`). The backend already exists; the spec must match what it supports and list gaps instead of inventing behavior." (The full description covers roles, the NFC + smart camera fueling flow, the on-device reading rules, rejection reasons, background payment, other screens, product rules and story priorities. All of it is reflected below.)

**Sources used**:
- Screen inventory: [design/screens.md](design/screens.md). The Figma link in the request (`PUdvMhJHDucJDl8lp7HL4U`) could not be read by the connected account; the inventory comes from file `QfFkhr446lqQCdY1W1tyL8`. Ciro Fuel uses the app's own colors, fonts and assets, not the Figma values (decision of 2026-12-06, in the inventory).
- Real UI screenshots (2026-12-07): `screenshots/real_ui/`. Fuel takes their look, not their flow changes ([design/screens.md §8](design/screens.md), D-9).
- Backend API reference (2026-12-07): [API.md](API.md). Where it differs from the contracts, the backend gaps or a requirement below, API.md wins; [API.md alignment](#apimd-alignment-2026-12-07) lists what changed (A-1 to A-10).
- Backend: `ciro-app-backend-local/src/modules/ciro-fuel` (the request named `../chat-app-backend`, which has no Ciro Fuel module). What it does and doesn't support is in [Backend gaps](#backend-gaps).

## Clarifications

### Session 2026-12-06

- Q: What happens when the smart camera can't read a step after several rescans? → A: It depends on the step. There is no review by Ciro admins.
  - **Dashboard steps**: after 3 failed attempts, the driver can ask the owner for permission to skip the step. The backend team is building this (G-34). Details are in FR-026 and FR-031 to FR-034.
  - **Pump display**: it can't be skipped. After 3 failed attempts, the driver sends the last camera frame to the owner, who types the liters, price per liter and total from it. The usual warnings and checks then run (FR-038, FR-039, G-37).
- Q: How does the driver give the tank level after fueling? → A: They pick a gauge position (empty, ¼, ½, ¾, full), and the app works out the liters from the car's tank capacity. The backend requires this value, but the camera can't read fuel gauges, so it is never a camera reading (FR-045). *Since 2026-12-07 (A-1) the driver picks it on the dashboard-before step: the backend wants the level before fueling.*
- Q: What does the driver do when the fuel is in the car but no payment was made? → A: The app says no payment was made, tells them to pay the station another way, and offers **Start again** (FR-052).
- Q: Where does Ciro Fuel live in the app? → A: As an entry on the existing wallet home, the screen that also holds Family Allowance, because fuel is paid from the shared Ciro wallet (FR-001).
- Q: How does a phone without NFC, or with NFC off, start a session? → A: By scanning the car QR code with the camera. Typing a code isn't offered (FR-015).
- Q: Is the fuel type picked by the driver or taken from the car? → A: Taken from the car and shown read-only. Liters, price per liter and total come only from the smart camera and the driver can't edit them. The only exception is the owner's pump entry, below (FR-024, FR-039, FR-041).
- Q: Is the car photo an uploaded file or a link? → A: The owner takes or picks a photo. The app uploads it with the app's existing file upload and saves the returned link as the car's photo (FR-061, G-20). *Replaced on 2026-12-07 (A-4): the server sets the car image from the brand and model; the app sends no photo.*
- Q: Who creates stations and sets tag ids and fuel prices? → A: Ciro admins only, outside the app. Out of scope for this feature. *Tag ids changed on 2026-12-16: owners pair them in the app (FR-069). Stations and prices stay admin-only.*
- Q: Are the odometer and D.T.E. readings saved on the backend, and does the owner see them? → A: Yes. Both dashboard steps send the read values and the raw text the smart camera read inside the guide box, and the backend stores both (G-02). The owner sees the odometer and D.T.E. in the transaction detail. The raw text is kept for audits and isn't shown in the app (FR-036, FR-081).
- Q: Can the QR code on the dashboard start a fueling session instead of the tag? → A: Yes, as the fallback when the phone has no NFC or NFC is off. The tag stays the main way (FR-015).
- Q: What happens when the owner's wallet doesn't have enough money after a session is accepted, who is told, and can the driver do anything? → A: Warn early and tell both. When the session starts, the driver gets a hint if the owner's wallet can't cover a full tank, without the amount (FR-016). If the payment still fails, the driver sees that the owner's wallet didn't have enough money and pays the station another way, and the owner is told to top up (FR-055). The payment isn't retried. Showing drivers the owner's remaining balance is a later enhancement.
- Q: Is the owner notified when a driver fuels one of their cars? → A: Yes, by push, when a driver's fueling is paid and when it is rejected. The owner's own fuelings don't notify (FR-058).
- Q: Does an owner see transactions for one car or all cars together, with filters? → A: All cars in one list, newest first, with filters for car, driver, month and payment status. A car's screen opens the list filtered to that car (FR-080, FR-067).

### Session 2026-12-13

- Q: Where do the cars a user drives for someone else show, next to the cars they own? → A: No. Ciro Fuel home has two sides, **Owner** and **Driver**. The owner side follows `screenshots/real_ui/owner_home.png` (wallet, Vehicles, Drivers, history) and never lists cars the user only drives. The driver side holds "My cars" (the cars the user drives) and the invitations. A user who is both switches between the sides with a two-option switch under the top bar; a user who is only one of them sees only that side, with no switch (FR-002, FR-075, R-17).
- Q: What is "My cars"? → A: The cars the user **drives**, on the driver side (FR-075). The cars the user **owns** are "Vehicles" (المركبات) on the owner side, as in the real UI.

### Session 2026-12-16

- Q: Can owners pair the car tag themselves? → A: Yes. The add-car and edit-car forms have an optional **Car tag** field, filled by scanning the tag (FR-069). Ciro admins can still pair any tag. *Replaces the 2026-12-06 answer "Ciro admins only" for tag ids; stations and prices stay admin-only.*
- Q: Which id is scanned? → A: The NFC tag's UID, stored as the car's `nfcId`. The car's own `id` is generated by the server and is never scanned or typed.

## Definitions

These terms have exactly these meanings in this spec:

- **Owner**: the Ciro user who registered a car. Fuel for that car is paid from the owner's Ciro wallet.
- **Driver**: a Ciro user who accepted an owner's invitation to drive a car. The owner can also fuel their own car without inviting themselves.
- **Car tag**: the NFC tag fixed to a car. Tapping it with the phone tells Ciro Fuel which car is being fueled. A car can be fueled only if it is active and a tag has been paired with it. The owner pairs it by scanning it in the app (FR-069), or a Ciro admin pairs it.
- **Car QR code**: the QR code Ciro places on a car's dashboard. It carries the same id as the car tag, so scanning it identifies the car the same way. It is the fallback for phones without NFC (FR-015).
- **Partner station**: a fuel station registered in Ciro Fuel, with a location, an address and the fuel types it sells. Only active stations accept fueling.
- **Published price**: the price per liter that Ciro Fuel holds for each fuel type. There is one national price per fuel type, not one per station. The backend checks pump prices against it.
- **Fueling session**: one fueling of one car, from the tag tap to the final decision. A car can have only one open session at a time. A session expires when **30 minutes pass without it moving to the next step**.
- **Session steps**:
  1. **Tag tap**: the driver taps the car tag at the pump, or scans the car QR code when the phone has no NFC or NFC is off.
  2. **Dashboard before**: dashboard photo before fueling.
  3. **Pump display**: pump display photo after fueling, plus the car's fuel type.
  4. **Dashboard after**: dashboard photo after fueling, plus the tank level.

  Then **Finish**: the backend checks the evidence and accepts or rejects the session.
- **Session outcome**: *accepted*, *rejected* (with one or more reasons) or *expired*.
- **Smart camera**: the camera screen used in steps 2 to 4. It reads numbers from the live camera picture on the phone itself, with no internet and no cost per reading.
- **Locked value**: a number the smart camera read the same way in 3 frames in a row. Once locked, it can't be changed, only thrown away with **Rescan**.
- **Evidence photo**: the camera frame the step's values were locked from. Each session has three: dashboard before, pump display, dashboard after. For a skipped step, or pump numbers entered by the owner, it is the last camera frame sent with the request.
- **Skip permission**: the owner's permission for a driver to move past a dashboard step the smart camera couldn't read. A skipped step has a photo but no readings. The pump display step can't be skipped, because its numbers are what gets paid; the owner enters them instead (pump entry).
- **Pump entry**: when the smart camera can't read the pump display, the owner types its liters, price per liter and total from the last camera frame. It is the only time a number in a session is typed, and only the owner can do it.
- **Failed attempt**: one scan that reaches the tips (about 10 seconds without a lock, FR-025).
- **D.T.E.**: "distance to empty", the range in km that many dashboards show.
- **Fuel transaction**: the payment record created when a session is accepted. Its payment status is one of *pending*, *processing*, *completed*, *failed* or *canceled*.
- **Ownership category**: how the owner classes a car: *private*, *family* or *business*.
- **Fuel types**: Gasoline 91, Gasoline 95, Gasoline 98, Diesel, Kerosene.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Driver fuels a car at a partner station and the owner's wallet pays (Priority: P1)

A driver is at the pump of a partner station. They open Ciro Fuel, tap **Start fueling** and tap the car tag with the phone. Ciro Fuel identifies the car and the station and opens a fueling session.

The driver then goes through three camera steps:
1. They point the smart camera at the dashboard. It reads the odometer, the D.T.E. and any QR code shown with the dashboard.
2. They fuel the car, then point the camera at the pump display. It reads the liters, the price per liter and the total. The fuel type is the car's and can't be changed.
3. They point the camera at the dashboard again, which reads the odometer and D.T.E. once more, and pick the tank level on a gauge (empty, ¼, ½, ¾ or full).

The driver never types any of the numbers the camera reads. If the camera can't read the dashboard after 3 tries, the driver can ask the owner for permission to skip that step. If it can't read the pump display, the driver can ask the owner to type the pump numbers from the photo. Ciro Fuel then checks everything. If the session is accepted, the fuel is paid from the owner's Ciro wallet in the background and the driver sees the payment status. If it is rejected, the driver sees each reason in plain words. The driver can leave the app at any step and come back to the same step.

**Why this priority**: this is the product. Smart camera reading is the only way numbers get into a session, so the flow and the camera ship together.

**Independent Test**: this story can be tested without any other story:
- Set up one test owner with money in their Ciro wallet.
- Set up one active car with a paired tag, a fuel type and a tank capacity. The car can be created directly in the backend, so P2 isn't needed.
- Set up one active test station at the tester's location, with published prices.

The owner then fuels their own car, so no invitation (P3) is needed, from tag tap to a completed payment. Repeat with a pump display whose price per liter differs from the published price to see a rejection. On a phone without NFC, start by scanning the car QR code. To test a skip request once the backend supports it (G-34), add a second user to the car's drivers directly in the backend.

**Acceptance Scenarios**:

1. **Given** a driver of an active car with a paired tag, standing at an active partner station, online, with location and NFC allowed, **When** they tap Start fueling and then tap the car tag, **Then** a session opens and the app shows the car (photo, brand, model, plate, fuel type) and the station (name, address), and moves to the dashboard-before step.
2. **Given** the driver is not near any active partner station, **When** they tap the tag, **Then** no session opens and the app says they must be at a Ciro Fuel partner station.
3. **Given** the tapped car is one the user neither owns nor drives, **When** they tap the tag, **Then** no session opens and the app says they aren't a driver of this car.
4. **Given** the car already has an open session (theirs on another phone, or another driver's), **When** they tap the tag, **Then** no session opens and the app says the car is already being fueled and to try again later, because an abandoned session frees the car 30 minutes after its last step. The backend doesn't say when that will be.
5. **Given** the dashboard-before step, **When** the driver holds the dashboard inside the guide box and the odometer (and the D.T.E., if one is shown) read the same in 3 frames in a row, **Then** the phone gives a light haptic, the values lock and are shown read-only, and the frame they were read from becomes the evidence photo.
6. **Given** locked values on any camera step, **When** the driver taps Rescan, **Then** the values and the photo are thrown away and reading starts again from the beginning.
7. **Given** any camera step, **When** nothing locks within about 10 seconds, **Then** the screen shows tips (move closer, avoid glare, turn on the torch) and a Rescan button. It never offers the driver a way to type the numbers.
8. **Given** the dashboard step is locked and the phone is offline, **When** the driver taps Continue, **Then** nothing is sent, the app says the step needs a connection, and the locked values and photo stay on screen until the driver taps Continue again while online.
9. **Given** the dashboard-before step was accepted by the server, **When** the next screen opens, **Then** it tells the driver which fuel to ask for (the car's fuel type) and its published price per liter.
10. **Given** the pump-display step, **When** liters, price per liter and total all lock, **Then** they are shown read-only, next to the car's fuel type, which is also read-only.
11. **Given** locked pump values, **When** the station doesn't sell the car's fuel type, the liters are more than the tank holds, the price per liter differs from the published price, or the total isn't liters × price per liter, **Then** the app warns, before sending, that the payment will probably be rejected and why, and suggests Rescan. The driver can still continue.
12. **Given** the dashboard-after step, **When** the odometer (and D.T.E.) lock and the driver picks a gauge position (empty, ¼, ½, ¾ or full), **Then** the app shows the liters it works out from the tank capacity and the driver can send the step. Sending it also finishes the session in the same action.
13. **Given** the session is accepted, **When** the result screen opens, **Then** it shows the car, station, fuel type, liters, price per liter, total charged, date and time, "Paid from the owner's Ciro wallet" and the current payment status. The status updates on its own until it is completed, failed or canceled.
14. **Given** the session is rejected, **When** the result screen opens, **Then** it lists every rejection reason with its message (see FR-053), says no payment was made, tells the driver to pay the station another way, and offers **Start again** (FR-052).
15. **Given** an open session at any step, **When** the driver closes the app and opens Ciro Fuel again within 30 minutes of the last step, **Then** the app returns to the step the session reached, with earlier steps shown as done.
16. **Given** an open session, **When** 30 minutes pass without progress and the driver comes back, **Then** the app says the session expired and that they must tap the car tag, or scan the car QR code, to start again.
17. **Given** the payment fails, **When** the driver looks at the result, **Then** it shows "Payment failed" and, when the cause was the owner's wallet not having enough money, says so. It does not say the fuel was paid, tells the driver to pay the station another way, and offers **Start again**. The owner is told to top up (FR-055).
18. **Given** a dashboard step with 3 failed attempts, **When** the "Can't read" screen opens, **Then** it shows tips, Rescan and **Ask the owner to skip this step**, and still offers no way to type the numbers.
19. **Given** the driver asked to skip a dashboard step, **When** the owner approves, **Then** the step shows as "Skipped with the owner's permission" and the session moves to the next step.
20. **Given** the driver asked to skip a dashboard step, **When** the owner declines, **Then** the driver is told and can rescan or leave.
21. **Given** the pump display step with 3 failed attempts, **When** the "Can't read" screen opens, **Then** no skip is offered. The screen offers **Ask the owner to enter the pump numbers**, Rescan, and a note that the driver can also pay the station another way.
22. **Given** the owner is fueling their own car and a dashboard step has 3 failed attempts, **When** they tap **Skip this step** and confirm, **Then** the step is skipped without a request.
23. **Given** a phone without NFC, or with NFC off, **When** the driver taps Start fueling, **Then** the app offers **Scan car QR code**, and scanning the QR code on the car's dashboard opens the session exactly as a tag tap would, with the same checks and messages.
24. **Given** the owner's Ciro wallet can't cover a full tank of the car's fuel type at the published price, **When** the session opens, **Then** the driver sees a hint that the owner's wallet may not cover a full tank, without the balance, and can still continue.
25. **Given** a driver fuels one of the owner's cars, **When** the payment completes or the session is rejected, **Then** the owner gets a push notification with the car, the driver and either the liters and amount or the rejection reasons. Tapping it opens the details. The owner gets none for their own fuelings.
26. **Given** the driver asked the owner to enter the pump numbers, **When** the owner types the liters, price per liter and total from the photo and sends them, **Then** the session moves to the dashboard-after step, and the driver sees the numbers read-only, marked "Entered by the owner from the photo".
27. **Given** a pump entry request, **When** the owner declines it, **Then** the driver is told and can rescan or pay the station another way.
28. **Given** the owner is fueling their own car and the pump display step has 3 failed attempts, **When** they tap **Enter the pump numbers** and confirm, **Then** they type the numbers from the last camera frame, with the same warnings, and the session moves on.

---

### User Story 2 - Owner adds and manages their cars (Priority: P2)

An owner opens Ciro Fuel and sees the owner side of its home: their Ciro wallet balance (hidden until they tap to show it), a way to top up, and their cars under "Vehicles". They add a car with its brand, model, Saudi plate (Arabic or Latin letters), vehicle category, fuel type, tank capacity and total kilometers, and can scan the car's NFC tag to pair it. They set its ownership category (private, family or business). Later they edit its details or delete it.

**Why this priority**: drivers can't fuel a car that hasn't been registered. P1 can be tested with seeded cars, so car management comes second.

**Independent Test**: as a new owner, add a car with valid details, see it on the home screen and in its detail screen, change its category and tank capacity, try a duplicate plate and an invalid plate, then delete it. No other story is needed.

**Acceptance Scenarios**:

1. **Given** an owner with no cars, **When** they open Ciro Fuel, **Then** they see an empty state that explains what Ciro Fuel does and offers **Add car**.
2. **Given** the add-car form, **When** the owner fills in every field correctly and saves while online, **Then** the car is created and appears in their list with its photo, brand, model and plate.
3. **Given** the add-car form, **When** the plate isn't 3 letters followed by 1 to 4 digits, or mixes Arabic and Latin letters, **Then** the form shows what a valid plate looks like and doesn't save.
4. **Given** a plate that is already registered in Ciro Fuel, **When** the owner saves, **Then** the app says this plate is already registered and keeps what they typed.
5. **Given** a car, **When** the owner changes its ownership category, **Then** the new category shows on the car.
6. **Given** a car, **When** the owner edits any field and saves, **Then** the same rules as adding apply and the changes show everywhere the car appears.
7. **Given** a car, **When** the owner deletes it and confirms, **Then** it disappears from their list and its drivers can no longer fuel it.
8. **Given** a car with no tag paired, **When** the owner opens it, **Then** it shows that the car can't be fueled until a tag is paired, and offers **Pair tag**.
9. **Given** the owner is offline, **When** they open Ciro Fuel, **Then** they see their last loaded cars marked as possibly out of date, and add, edit and delete say they need a connection.
10. **Given** the add-car form on a phone with NFC on, **When** the owner taps **Scan tag** and holds the phone to the car tag, **Then** the field shows the tag as read, and saving pairs it with the new car.
11. **Given** a tag already paired with another car, **When** the owner saves, **Then** the app says the tag is already in use, keeps every other value, and shows nothing about the other car.
12. **Given** a car with a paired tag, **When** the owner unpairs it and confirms, **Then** the car shows that it can't be fueled until a tag is paired, and the tag can be paired with another car.

---

### User Story 3 - Owner invites drivers; drivers accept or reject (Priority: P3)

An owner invites a Ciro contact to drive one of their cars. The contact sees the invitation (who sent it and which car) and accepts or rejects it. Once they accept, the car appears in their "My cars" list on the driver side of Ciro Fuel home and they can fuel it. The owner sees each car's drivers and pending invitations, and can remove a driver from a car.

**Why this priority**: owners can fuel their own cars without this. Drivers widen who can use a car.

**Independent Test**: with two test users and one car owned by the first, invite the second, accept as the second, and check the car in their "My cars". Have the second user start a fueling session; the tag tap must succeed. Remove them as owner, then check that a new tag tap is refused. Repeat with a rejection.

**Acceptance Scenarios**:

1. **Given** an owner's car, **When** the owner taps **Invite driver**, **Then** they can pick from their contacts who use Ciro, and can't pick themselves.
2. **Given** an invitation was sent, **When** the invited user opens Ciro Fuel, **Then** they see it with the owner's name and photo and the car's photo, brand, model and plate, plus **Accept** and **Reject**.
3. **Given** a pending invitation, **When** the driver accepts it, **Then** the car appears in their "My cars" and the owner sees them as a driver of that car.
4. **Given** a pending invitation, **When** the driver rejects it, **Then** the owner sees it as rejected and can invite that person again.
5. **Given** a driver of a car, **When** the owner removes them and confirms, **Then** the car leaves the driver's "My cars" and their next tag tap on that car is refused.
6. **Given** a user who already drives a car or has a pending invitation for it, **When** the owner tries to invite them to the same car, **Then** the app says so instead of sending a second invitation.

---

### User Story 4 - History, fuel prices and partner stations (Priority: P4)

An owner sees every fuel transaction for all their cars in one list, newest first, narrows it by car, driver, month or payment status, and opens one to see its details and the three evidence photos. On the home screen they see how much was spent and how many liters were fueled this month. Anyone can check today's published price for each fuel type and browse the partner stations, with the fuel types each sells.

**Why this priority**: useful for checking and planning, but fueling and paying work without it.

**Independent Test**: after at least one accepted and one failed fueling, the owner opens the history:
- Both transactions show with the right status.
- The detail of each shows the three photos.
- The monthly totals count only completed payments.
- Filtering by car, driver, month and payment status shows only the matching transactions.

Separately, open the prices screen and the stations list and compare them with the backend's data.

**Acceptance Scenarios**:

1. **Given** an owner with transactions, **When** they open the history, **Then** each row shows the car, driver, date and time, liters, amount in SAR and payment status, newest first.
2. **Given** a transaction, **When** the owner opens it, **Then** they see the car, driver, station, fuel type, liters, price per liter, amount, status, date and time, and the three evidence photos, each of which can be opened full screen.
3. **Given** an owner with no transactions, **When** they open the history, **Then** an empty state explains that fuelings by them and their drivers will appear here.
4. **Given** the prices screen, **When** it loads, **Then** it shows the price per liter for each of the five fuel types in SAR with 2 decimals, and when the prices were last updated.
5. **Given** the stations screen with location allowed, **When** it loads, **Then** it lists active partner stations nearest first, each with its name, address, distance and the fuel types it sells.
6. **Given** location isn't allowed, **When** the stations screen loads, **Then** it lists stations by name, without distances.
7. **Given** the history, **When** the owner filters by any mix of car, driver, month and payment status, **Then** only matching transactions show, newest first, the active filters are visible, and one action clears them. If nothing matches, the screen says so and offers to clear the filters.
8. **Given** a car's detail screen, **When** the owner opens its full history, **Then** the history opens filtered to that car, and the owner can remove that filter.

---

### Edge Cases

**Starting a session**
- The phone has no NFC, or NFC is turned off: the app offers **Scan car QR code** instead (FR-015). When NFC is only turned off, it also links to the setting where the phone allows it.
- The car QR code can't be found or read (no sticker, damaged sticker): the app says to use the car tag on a phone with NFC. Typing the code isn't offered.
- Location permission is denied or the location can't be found: no session opens; the app explains why location is needed and links to settings.
- The tag isn't linked to any active car (unknown tag, or the owner deactivated or deleted the car): "This tag isn't linked to an active car."
- The station at this location is inactive: "This station isn't accepting Ciro Fuel right now."
- The car has no fuel type or tank capacity: "This car's details are incomplete. Ask the owner to add its fuel type and tank capacity."
- The driver taps the tag again while their own session is open: the app returns to that session if this phone still knows it (see [Backend gaps](#backend-gaps), G-03).

**Smart camera**
- Camera permission is denied: the app explains why the camera is needed and links to settings. No photo can come from the gallery.
- Glare, blur, a dark garage or a dirty display: tips and Rescan appear after about 10 seconds without a lock (FR-025). After 3 failed attempts on a dashboard step, the driver can ask the owner to skip it. A pump display that can't be read can't be skipped; the driver can ask the owner to enter its numbers from the photo instead (FR-038).
- The dashboard shows no D.T.E.: the step locks on the odometer alone.
- No QR code is visible with the dashboard: the step continues without it.
- A value is read with impossible precision, such as a price per liter of 2.335 SAR: it can't be sent, so the app treats it as a misread and asks for a rescan.
- The odometer after fueling is lower than before: the app warns that this looks like a misread and suggests Rescan. The driver can still continue.

**Requests to the owner (skip and pump entry)**
- The owner doesn't answer: the request stays waiting. If the session expires first, the driver sees the expired message and the owner sees that the request no longer needs an answer. Whether a waiting request keeps the session open is for the backend design to decide (G-34).
- The owner is offline or has notifications off: the request shows at the top of their Ciro Fuel home the next time they open it.
- The driver leaves while a request is waiting: coming back returns to the waiting screen (FR-056).
- The camera locks while a request is waiting: the driver can withdraw the request and send the step normally.
- The owner types pump numbers that don't match the photo: the warnings in FR-042 and the checks at Finish still apply, and the photo is kept with the numbers so they can be audited (SC-004).

**Network and session**
- The connection drops while a step is being sent: the app shows that the step wasn't sent and lets the driver send it again. It never shows the step as done until the server confirms it.
- The session expires while the driver is still pumping (more than 30 minutes since the dashboard-before step): sending the pump step fails with "session expired", and the driver must start again.
- The step was already sent from this phone and accepted, but the response was lost: when the driver retries, the app reloads the session and moves to the step the server shows.
- Finishing fails after the dashboard-after step was accepted: the app shows a **Finish** button to retry. Finishing an already-accepted session is safe to repeat.

**After the decision**
- The session is rejected or the payment fails after the fuel is already in the car: the app says no payment was made and tells the driver to pay the station another way. **Start again** helps only while the pump display still shows this sale (FR-052).
- The owner removes the driver while the driver's session is open: the session can still finish. Only new tag taps are refused.
- The low-balance hint showed, but the owner tops up before the payment runs: the payment uses the balance at the time it runs, so it can still succeed. Without the hint, the payment can still fail if the owner spends the money meanwhile.
- The owner deletes a car that has transactions: the transactions stay in the history.

## Requirements *(mandatory)*

### Functional Requirements

FR numbers are stable ids, grouped by topic, not a sequence. Each topic starts at a new ten (FR-010, FR-020, …), so some numbers are unused: FR-044, FR-048, FR-049 and FR-059 inside their topics, and the ends of some tens. Some ids sit with the rules they belong to rather than in number order:
- FR-038 and FR-039 (pump entry by the owner) sit with the owner-request rules, after FR-034;
- FR-058 (owner pushes) sits with the payment rules, before FR-056.

Ids are never renumbered, because the plan, the tasks and the backend gaps refer to them.

#### General

- **FR-001**: Users MUST be able to open Ciro Fuel from an entry on the wallet home, the screen that also holds Family Allowance, and return to where they came from.
- **FR-002** *(changed 2026-12-13)*: Ciro Fuel's home MUST have two sides, and content of one side MUST NOT show on the other:
  - the **owner side** (waiting skip requests, the unpaid banner, wallet with **Top up** and this month's figures, "Vehicles" with **Add car**, drivers, history), shown when the user owns at least one car or has none and isn't invited to any;
  - the **driver side** ("My cars", the invitations entry), shown when the user drives or is invited to at least one car.
  - When both apply, a two-option switch (**Owner** / **Driver**) under the top bar MUST move between the sides. The phone MUST remember the last side picked and open on it; the first time, it opens on the owner side. When only one side applies, the switch MUST NOT show.
  - **Start fueling** and the resume banner (FR-056) MUST be on both sides.
  - A user with no cars and no invitations sees the owner side's empty state (FR-005) with **Add car**.
- **FR-003**: Every screen MUST be available in Arabic and English, with right-to-left layout in Arabic, and every text MUST exist in both languages.
- **FR-004**: Money MUST be shown in SAR with exactly 2 decimals in both languages. Liters MUST be shown with the precision read from the pump (2 or 3 decimals).
- **FR-005**: Every screen MUST have a loading state, an empty state where a list can be empty, an offline state and an error state with a way to retry.
- **FR-006**: These actions MUST run only while online, MUST NOT be queued for later, and MUST NOT be shown as done before the server confirms them:
  - starting a session
  - sending each session step
  - finishing a session
  - asking to skip a step, withdrawing that request, and approving or declining it
  - adding, editing or deleting a car, changing its category, and pairing or unpairing its tag
  - sending, accepting, rejecting or removing a driver

  When offline, the app MUST say that the action needs a connection.
- **FR-007**: Lists and details already loaded MAY be shown while offline, marked as possibly out of date.
- **FR-008**: Error messages MUST be plain, specific to the problem and in the user's language. Raw server messages MUST NOT be shown.

#### Starting a fueling session (P1)

- **FR-010**: **Start fueling** MUST open a screen that explains the four steps and reminds the driver to be at a partner station, then asks them to tap the car tag.
- **FR-011**: On a tag tap, the app MUST send the tag's id and the phone's current location to open a session. If location is denied or unavailable, it MUST explain the problem and not try.
- **FR-012**: When the session opens, the app MUST show the car (photo, brand, model, plate, fuel type) and the station (name, address).
- **FR-013**: When the session can't open, the app MUST show a specific message for each of these cases: the tag isn't linked to an active car; the driver isn't at a partner station; the station is inactive; the user doesn't own or drive the car; the car's fuel type or tank capacity is missing; the car already has an open session.
- **FR-014**: A session MUST be treated as expired when 30 minutes pass without it moving to the next step.
- **FR-015**: When the phone has no NFC or NFC is off, the start screen MUST offer **Scan car QR code**. The value read from the car QR code MUST be sent in place of the tag's id, with the phone's location, and every other rule (FR-011 to FR-014) MUST be the same. The app MUST NOT offer typing the code.
- **FR-016**: When the session opens, if the owner's Ciro wallet can't cover a full tank of the car's fuel type at the published price, the app MUST show a hint that the owner's wallet may not cover a full tank and that the driver may need to pay the station another way. The hint MUST NOT show the balance and MUST NOT block the session. When owners fuel their own car, the hint MAY show their balance and **Top up**.

#### Smart camera (P1, steps 2 to 4)

- **FR-020**: Each camera step MUST show the live camera with a guide box sized for what is being read (dashboard or pump display). Only the area inside the box MUST be read.
- **FR-021**: Reading MUST happen on the phone, MUST work with no connection, and MUST cost nothing per reading. No picture leaves the phone until the driver sends the step or a request to the owner.
- **FR-022**: A step MUST lock only when each of its required values has read the same in the same 3 frames in a row. When it locks, the phone MUST give one light haptic, the values MUST lock, and the third of those frames MUST become the step's evidence photo.
- **FR-023**: While reading, the screen MUST show the progress of each value (not yet found, reading, locked).
- **FR-024**: Drivers MUST NOT type or edit read values (odometer, D.T.E., liters, price per liter, total) anywhere in the app. Locked values MUST be shown read-only. The only action on them MUST be **Rescan**, which throws away all values and the photo of that step and starts reading again. The one exception is the owner's pump entry (FR-039), where the owner types the liters, price per liter and total from the photo. Dashboard values are never typed.
- **FR-025**: If nothing locks within about 10 seconds, the screen MUST show tips (move closer, avoid glare, turn on the torch) and Rescan. There MUST be no manual-entry fallback for the driver.
- **FR-026**: After 3 failed attempts in the same step, the app MUST show a "Can't read" screen with the tips and Rescan. The count MUST restart when the step changes.
  - On a dashboard step, the screen MUST also offer **Ask the owner to skip this step** (FR-031).
  - On the pump display step, the screen MUST NOT offer a skip. It MUST offer **Ask the owner to enter the pump numbers** (FR-038) and say that the driver can also keep rescanning or pay the station another way.
- **FR-027**: Every camera step MUST have a torch on/off control.
- **FR-028**: The photo sent with a step MUST be the evidence photo from FR-022, or, for a skipped step or an owner's pump entry, the frame sent with the request (FR-031, FR-038). It MUST never be a picture from the gallery.
- **FR-029**: The camera preview MUST stay smooth while reading.
- **FR-030**: Reading analog or bar gauges (fuel level, temperature) is NOT part of this feature. The tank level comes from the gauge position the driver picks (FR-045).

#### Asking the owner for help with an unreadable step (P1)

The backend for skips is being built (G-34). Pump entry is G-37.

- **FR-031**: **Ask the owner to skip this step** MUST ask for confirmation, then send the owner a request with the car, driver, station, step and the last camera frame. The request MUST NOT carry any typed reading. Only one request per step MAY be waiting at a time. When the owner is fueling their own car, the app MUST instead offer **Skip this step**, which skips it after a confirmation, without a request.
- **FR-032**: While a request is waiting, the driver's screen MUST show that it is waiting for the owner, the time left before the session expires, and **Withdraw request**, which returns to the camera.
  - If the owner approves, the session MUST move to the next step.
  - If the owner declines, the app MUST say so and let the driver rescan or leave.
  - If the session expires first, the app MUST show the expired message (FR-054).
- **FR-033**: The owner MUST get a push notification for each request (skip or pump entry) and MUST see waiting requests at the top of Ciro Fuel home. A skip request screen MUST show the car, driver, station, step, time sent and the camera frame, with **Approve** and **Decline**. A pump entry request MUST open the entry screen (FR-039). A request whose session has ended MUST show that it no longer needs an answer.
- **FR-034**: A skipped step MUST show as "Skipped with the owner's permission", with when it was approved, in the session's progress, on the result screen and in the transaction detail (FR-081). It MUST show no readings.
  - When the dashboard-before step is skipped, the odometer check in FR-046 MUST NOT run.
  - When the dashboard-after step is skipped, the tank level picked on the dashboard-before step is still sent (FR-045), and sending it MUST finish the session (FR-047).
- **FR-038**: On the pump display step, **Ask the owner to enter the pump numbers** MUST ask for confirmation, then send the owner a request with the car, driver, station, the car's fuel type and the last camera frame. The driver MUST NOT type any number. Only one request MAY be waiting at a time.
  - The driver's waiting screen MUST work as in FR-032.
  - If the owner sends the numbers, the session MUST move to the dashboard-after step.
  - If the owner declines, the app MUST say so and let the driver rescan or pay the station another way.
  - When owners fuel their own car, the app MUST instead offer **Enter the pump numbers**, which opens the entry screen (FR-039) for them after a confirmation.
- **FR-039**: The pump entry screen MUST show the camera frame (zoomable, full screen), the car, driver, station, the car's fuel type and its published price per liter. It MUST have three fields: liters (up to 3 decimals), price per liter and total (SAR, whole halalas, FR-043).
  - The warnings in FR-042 MUST run on the typed numbers before sending.
  - **Send** MUST send the pump step with those numbers and the frame as its photo. **Decline** MUST end the request.
  - The checks at Finish and the rejection reasons (FR-053) MUST be the same as for camera-read numbers.
  - Numbers entered this way MUST show as "Entered by the owner from the photo", with when, in the session's progress, on the result screen and in the transaction detail (FR-081).

#### Steps 2 to 4 (P1)

- **FR-035**: The dashboard-before step MUST read the odometer (required, whole km), the D.T.E. (when the dashboard shows one, km) and the QR code shown with the dashboard (when there is one).
- **FR-036**: Each dashboard step MUST send the evidence photo, the read values and the raw text the smart camera read inside the guide box. Until the backend stores the values and the text (G-02), it ignores them and keeps only the photo. The app sends them anyway.
- **FR-037**: After the dashboard-before step is accepted, the app MUST show which fuel to ask for (the car's fuel type), its published price per liter, and a reminder to keep the pump display readable.
- **FR-040**: The pump-display step MUST read the liters, price per liter and total. All three are required.
- **FR-041**: The pump-display step MUST send the car's fuel type and show it read-only. The driver MUST NOT be able to change it.
- **FR-042**: Before the pump step is sent, the app MUST warn, without blocking, when any of these is true:
  - the station doesn't sell the car's fuel type
  - the liters are more than the car's tank capacity
  - the price per liter isn't the published price for that fuel type
  - the total isn't liters × price per liter, rounded half-up to the halala

  Each warning MUST say that the payment will probably be rejected and suggest Rescan.
- **FR-043**: A price per liter or total that isn't a whole number of halalas MUST be treated as a misread and MUST NOT be sent.
- **FR-045** *(changed 2026-12-07, A-1)*: The dashboard-before step MUST ask the driver to pick where the fuel gauge points before fueling: empty, ¼, ½, ¾ or full, with none preselected. **Next** MUST stay disabled until one is picked. The dashboard-after step MUST read the odometer and D.T.E. again and MUST NOT ask for the gauge.
  - The app MUST turn the position into liters as that fraction of the car's tank capacity, rounded to the nearest 0.001 L. Empty is 0 L and full is the tank capacity.
  - The app MUST show those liters next to the choice, keep them with the open session on the phone, and send them with the dashboard-after step as `currentTankLevelLiters` (API.md: the level before fueling, used for the tank-space check). The tank level can therefore never be above the tank capacity.
  - If the phone no longer has that level when the dashboard-after step is sent (the session was resumed without it), that step MUST ask where the gauge was before fueling, with the same choices and rules.
- **FR-046**: If both dashboard steps were read and the odometer after fueling is lower than before, the app MUST warn that it looks like a misread and suggest Rescan, without blocking.
- **FR-047**: Sending the dashboard-after step MUST also finish the session in the same action. If finishing fails, the app MUST show a **Finish** button to retry.

#### Outcome and payment (P1)

- **FR-050**: When a session is accepted, the app MUST show the car, station, fuel type, liters, price per liter, total charged, date and time, that the money comes from the owner's Ciro wallet, and the payment status.
- **FR-051**: The payment status MUST update on screen on its own while the screen is open, until it is completed, failed or canceled. Each status MUST have a plain label (pending: "Waiting to pay"; processing: "Paying"; completed: "Paid"; failed: "Payment failed"; canceled: "Canceled"). The app MUST NOT say the fuel is paid before the status is completed.
- **FR-052**: When a session is rejected or its payment fails, the app MUST:
  - say that no payment was made through Ciro Fuel for this fueling;
  - tell the driver to pay the station another way, for example by cash or card at the station;
  - offer **Start again** with a new tag tap, and explain that it helps only while the pump display still shows this sale.
- **FR-053**: Each rejection reason MUST have its own message, using the values the backend returns. Every reason in the session MUST be listed:

  | Reason | Message (English intent) |
  |---|---|
  | Car fuel type mismatch | "The fuel type sent ({fuel type}) isn't this car's ({car's fuel type})." The app always sends the car's fuel type, so this shows only if the car changed during the session. |
  | Station doesn't sell this fuel | "This station doesn't sell {fuel type}, according to Ciro Fuel's records." |
  | Liters exceed tank capacity | "The pump shows {liters} L, which is more than this car's {tank capacity} L tank." |
  | Price per liter mismatch | "The pump's price per liter (SAR {price}) doesn't match the published price for {fuel type} (SAR {published price}). If a different fuel was pumped, that is why." |
  | Total mismatch | "The pump's total (SAR {total}) doesn't match {liters} L at the published price (SAR {calculated total})." |

- **FR-054**: An expired session MUST show: the session expired after 30 minutes without progress; tap the car tag (or scan the car QR code on a phone without NFC) to start again.
- **FR-055** *(changed 2026-12-07, A-8: the transaction does not show why a payment failed, so the owner's home banner shows for **any** failed payment, with neutral wording and **Top up**)*: When a payment fails because the owner's wallet doesn't have enough money:
  - the driver's result MUST say that the owner's wallet didn't have enough money, on top of FR-052;
  - the owner MUST get a push notification and see the failed fueling at the top of Ciro Fuel home, with **Top up**;
  - the payment MUST NOT be retried, because the backend treats it as final.
- **FR-058**: The owner MUST get a push notification when a driver's fueling of one of their cars is paid (car, driver, liters, amount) and when one is rejected (car, driver, reasons). Tapping a paid notice MUST open the transaction detail (FR-081). Tapping a rejection notice MUST show the car, driver, station, date and time and every reason (FR-053). Fuelings by the owners themselves MUST NOT notify them.

#### Leaving and coming back (P1)

- **FR-056**: The app MUST remember the driver's open session. When the driver comes back to Ciro Fuel, it MUST return to the step the session reached on the server, show earlier steps as done (or skipped), and show values locked in earlier steps if the phone still has them. If a skip or pump entry request is waiting, it MUST return to the waiting screen (FR-032).
- **FR-057**: Closing the flow mid-session MUST ask for confirmation. The confirmation MUST explain that the session stays open for up to 30 minutes after the last step and that, until then, nobody else can start fueling this car. *(2026-12-07, A-6: API.md has no cancel route, so **Cancel** only forgets the session on this phone; the server closes it after 30 idle minutes.)*

#### Owner home and cars (P2)

- **FR-060**: The owner home MUST show the owner's Ciro wallet balance (hidden until tapped, as elsewhere in the app), a **Top up** entry that adds money to that same Ciro wallet by card checkout, the owner's cars, and **Add car**. It MUST also show drivers (P3) and recent transactions (P4) when those stories are present.
- **FR-061**: Adding a car MUST ask for:

  | Field | Rule |
  |---|---|
  | Brand | Required |
  | Model | Required |
  | Plate | Required; see FR-062 |
  | Vehicle category | One of: sedan, SUV, crossover, pickup truck, hatchback, coupe, minivan, commercial van, truck |
  | Fuel type | One of the five fuel types |
  | Tank capacity | Liters, more than 0 and at most 300, up to 3 decimals |
  | Total kilometers | Whole number, 0 or more |
  | ~~Photo~~ | *Removed 2026-12-07 (A-4): the server sets the car image from the brand and model.* |

  **Save** MUST stay disabled until every required field is valid.

- **FR-062**: A plate MUST be 3 letters followed by 1 to 4 digits, ignoring spaces.
  - Latin plates use only these letters: A B D E G H J K L N R S T U V X Z, with digits 0–9.
  - Arabic plates use only these letters: أ ا ب ح د ر س ص ط ع ق ك ل م ن ه و ى ي, with digits 0–9 or ٠–٩.
  - Arabic and Latin letters MUST NOT be mixed in one plate.
- **FR-063**: A plate that is already registered MUST be refused with a clear message.
- **FR-064**: The owner MUST be able to edit every field from FR-061, with the same rules.
- **FR-065**: The owner MUST be able to delete a car after a confirmation. The confirmation explains that its drivers lose access and that past transactions stay in the history.
- **FR-066**: The owner MUST be able to set one ownership category per car (private, family or business), see it on the car and change it.
- **FR-067**: A car's detail screen MUST show all its fields, its category, whether a tag is paired, its drivers (P3), its recent transactions and a way to open the full history filtered to this car (P4).
- **FR-068**: Only the owner MUST be able to change or delete a car. Drivers see the car read-only.
- **FR-069**: The add-car and edit-car forms MUST offer an optional **Car tag** field, filled only by scanning the car's NFC tag:
  - **Scan tag** reads the tag's UID in the format of [contracts/nfc-qr.md §1](contracts/nfc-qr.md) and sends it as the car's `nfcId`. Typing it MUST NOT be offered. The car's own id is set by the server.
  - When the phone has no NFC, the field MUST be hidden and the car saved without a tag. When NFC is only turned off, the field MUST link to the setting where the phone allows it.
  - A read tag MUST show as "Tag read" with **Rescan** and **Remove**. The full UID MUST NOT be shown; the last 4 characters MAY be.
  - On edit and on the car's detail screen, the owner MAY pair a tag, replace it, or unpair it after a confirmation that the car can't be fueled without a tag.
  - A tag already paired with another car MUST be refused with a plain message (server code `FUEL_DEVICE_TAKEN`). Nothing about the other car may be shown, and every other value stays as typed.
  - Pairing, replacing and unpairing are online-only writes (FR-006). Deleting a car releases its tag.
  - Co-owners and drivers MUST NOT see or change the tag. A driver MUST never receive `nfcId` from any route, and the app MUST keep no part of it for a car the user drives (G-38).

#### Drivers and invitations (P3)

- **FR-070**: The owner MUST be able to invite a driver to a car by picking a contact who uses Ciro. The owner MUST NOT be able to invite themselves. The owner MUST NOT be able to invite someone who already drives that car or has a pending invitation for it.
- **FR-071**: For each car, the owner MUST see its drivers and its invitations with their status (sent, accepted, rejected).
- **FR-072**: An invited user MUST see each pending invitation (the owner's name and photo; the car's photo, brand, model and plate) and MUST be able to accept or reject it.
- **FR-073**: Accepting MUST add the car to the driver's "My cars" and make them able to fuel it. Rejecting MUST show as rejected to the owner, who MAY invite that person again.
- **FR-074**: The owner MUST be able to remove a driver from a car after a confirmation. From then on, that driver's tag taps on that car MUST be refused.
- **FR-075** *(changed 2026-12-13)*: "My cars", on the driver side only (FR-002), MUST list the cars the user drives, with the owner's name and each car's photo, brand, model, plate and fuel type. With one car it MUST show it as the large vehicle card of the real UI (photo, fuel type chip, plate, brand and model); with more, as side-scrolling car cards. With none (invitations only), it MUST say no owner has added the user as a driver yet, above the invitations entry. Cars the user owns MUST NOT appear in "My cars"; they are "Vehicles" on the owner side.

#### History, prices and stations (P4)

- **FR-080**: The owner MUST see the fuel transactions of all their cars in one list, newest first. Each row shows the car, driver, date and time, liters, amount and payment status.
  - The owner MUST be able to filter the list by car, driver, calendar month and payment status, alone or together. Active filters MUST be visible and clearable in one action.
  - When no transaction matches, the list MUST say so and offer to clear the filters.
  - Filters MAY run in the app until the backend supports them (G-18).
- **FR-081**: A transaction's detail MUST show the car, driver, station, fuel type, liters, price per liter, amount, payment status, date and time, and the three evidence photos, each viewable full screen. It MUST also show the odometer and D.T.E. readings once the backend stores them (G-02). The raw text behind them MUST NOT be shown. A skipped step MUST show as skipped (FR-034), and pump numbers entered by the owner MUST show as such (FR-039).
- **FR-082**: Evidence photos MUST be visible only to the car's owner and to the driver of that session.
- **FR-083**: The owner home MUST show the amount spent and liters fueled this calendar month, counting completed payments only.
- **FR-084**: The prices screen MUST show the published price per liter for each fuel type in SAR with 2 decimals, and when the prices were last updated.
- **FR-085**: The stations screen MUST list active partner stations with their name, address and the fuel types each sells. When location is allowed, it MUST be sorted nearest first and show distances; otherwise it MUST be sorted by name. A map view MAY be offered as well.

### Key Entities *(include if feature involves data)*

- **Car**: brand, model, plate, vehicle category, fuel type, tank capacity (liters), total kilometers, photo, active or not, paired tag (the owner sees whether one is paired and its last 4 characters; FR-069), owner, drivers.
- **Ownership category**: private, family or business, set by the owner for one car.
- **Driver invitation**: owner, invited user, car, and a status of sent, accepted or rejected.
- **Partner station**: name, address, location, the fuel types it sells, active or not.
- **Published prices**: one price per liter for each fuel type, with when they were last updated.
- **Fueling session**: car, driver, station, status (tag tapped → dashboard before → pump display → dashboard after → accepted, rejected or expired), the three evidence photos, which dashboard steps were skipped with the owner's permission, whether the owner entered the pump numbers (and when), fuel type, liters, price per liter, total, tank level after fueling (from the gauge position) and rejection reasons. When it is decided, it also records the official price, the calculated total and copies of the car's fuel type, tank capacity and owner and the station's fuel types at that moment.
- **Smart camera reading** (on the phone until the backend stores it): odometer, D.T.E. and QR value before; odometer and D.T.E. after; pump liters, price per liter and total. Each is tied to its evidence photo. Each dashboard step also keeps the raw text read inside the guide box, for audits.
- **Skip request**: a driver's request to skip one dashboard step of a session. It holds the session, the step, the driver, the owner, the last camera frame, when it was sent and answered, and its status: waiting, approved, declined, withdrawn, or ended with the session. The final fields and status names follow the backend design (G-34).
- **Pump entry request**: a driver's request for the owner to type a session's pump numbers from the photo. It holds the session, the driver, the owner, the last camera frame, the numbers the owner typed, when it was sent and answered, and its status: waiting, entered, declined, withdrawn, or ended with the session. The final fields follow the backend design (G-37).
- **Fuel transaction**: created for an accepted session. Records the amount paid, liters, fuel type, car, driver, owner, station, session and payment status, and for a failed payment its reason (not enough money in the owner's wallet, or another error).
- **Owner's Ciro wallet**: the shared Ciro wallet that pays for fuel. Its balance and top-up belong to the existing wallet feature.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In field tests, 90% of fueling sessions take less than 3 minutes of time in the app, from tag tap to result, not counting the time spent pumping.
- **SC-002**: In normal daylight or station lighting, the smart camera locks the dashboard and the pump display each within 5 seconds in at least 90% of attempts.
- **SC-003**: In an audit of at least 200 locked readings, at least 98% match what a person reads from the evidence photo.
- **SC-004**: In 100% of audited sessions, the numbers sent with a step are the numbers visible in that step's evidence photo.
- **SC-005**: Reading works in airplane mode in 100% of tests and costs nothing per reading.
- **SC-006**: The camera preview shows no visible stutter or freeze while reading, on the oldest phone the team chooses to support.
- **SC-007**: Each of the five rejection reasons shows its own message in both languages. In usability tests, at least 9 of 10 drivers can say why their session was rejected without help.
- **SC-008**: A driver who leaves during an open session and returns within its 30 minutes lands on the step the session reached in 100% of tests.
- **SC-009**: The payment status the driver sees catches up with a change on the server within 10 seconds while the result screen is open.
- **SC-010**: An owner can add a car, with the photo, in under 2 minutes.
- **SC-011**: No money step (tag tap, step send, finish) is ever sent while offline or replayed later. Tests find 0 queued or replayed sends.
- **SC-012**: Every screen passes a review of its loading, empty, offline and error states, in Arabic (right-to-left) and English.
- **SC-013**: In 100% of tests, a skipped step shows as skipped, with when the owner approved it, everywhere the session or its transaction is shown. No skipped step ever shows readings. Pump numbers entered by the owner show as entered by the owner in 100% of tests.
- **SC-014**: Drivers give the tank level with one tap. Tests find 0 sessions where the tank level was refused for being above the tank capacity.

## Assumptions

- **Wallet**: the owner's fuel money is their shared Ciro wallet, the same wallet used by the wallet and kids allowance features. Showing the balance reuses that feature. Topping up from Ciro Fuel uses the backend's card checkout, which adds money to the same wallet (FR-060). The wallet home's own top-up is still a placeholder.
- **Tags and stations**: owners pair their car's tag by scanning it in the app (FR-069, B-26). Ciro admins can still pair or replace any tag, and they place car QR codes and manage stations and published prices outside the app, through admin-key calls.
- **Dashboard values**: the odometer is required on both dashboard steps. The D.T.E. is read when the dashboard shows one, because not every car does. The QR code is optional ("if there is one"), and this feature makes no decision based on it.
- **Skip permission**: the backend team is building it (G-34). The spec picked these defaults; check them against the backend design:
  - a skip is offered after 3 failed attempts in one step;
  - only the dashboard steps can be skipped; when the pump display can't be read, the owner types its numbers from the photo instead (G-37);
  - the last camera frame goes with the request and becomes the step's photo;
  - a skipped dashboard-after step still sends the tank level;
  - an owner fueling their own car skips without a request.
- **Tank level**: a gauge position is accurate to about a quarter of a tank. That is enough for the backend's only check (not above the tank capacity).
- **Fuel type at the pump**: the app sends the car's fuel type, read-only, because pump displays don't reliably show the grade. If a different fuel was pumped, its price per liter won't match the published price for the car's fuel type, so the session is rejected for a price mismatch.
- **Prices**: there is one published price per fuel type nationally, because that is what the backend checks. Per-station prices aren't part of this feature.
- **Finding drivers**: drivers are picked from the owner's contacts who use Ciro, using the app's existing contact sync. Inviting people who don't use Ciro isn't supported.
- **Status updates**: payment status updates come from the app checking periodically, because the backend sends no live updates for fuel transactions.
- **Phones**: the phone needs a camera and location. NFC is the main way to start a session; phones without it, or with it off, scan the car QR code instead.
- **Car QR code**: it carries the same id as the car tag, because the backend's car lookup by "QR code" reads the tag id (G-35).
- **Offline data**: if the plan keeps a local copy of Ciro Fuel data, logout must clear it in the order the constitution sets (principle V-A).

## Differences from the design

The Figma frames show an earlier version of the flow. Where they differ from the request and the backend, this spec follows the request and the backend:

| # | Design | This spec |
|---|---|---|
| D-1 | The flow starts at the camera and identifies the car from a QR sticker. There is no NFC. | The flow starts with a tag tap, because the backend needs the tag's id. Scanning the car QR code is the fallback for phones without NFC (FR-015). |
| D-2 | C-02 reads the fuel gauge. C-03 shows "expected quantity" and "approx. amount" based on it. | No gauge reading. C-03 shows the fuel to ask for and its published price only. |
| D-3 | C-04 captures the pump display with a manual shutter. | The pump display locks automatically, like the dashboard (FR-022). |
| D-4 | Frame `1:583`, an odometer-only scan ("step 3 of 4"), isn't linked to anything. | It is the base for the dashboard-after step, with tank level input added. |
| D-5 | C-06 shows a bank card and says the money was "debited from your card". | The money comes from the owner's Ciro wallet. The result shows the payment status. B-11's line about the owner's log being updated is kept. |
| D-6 | Driver tiles on Owner / Home show a category (home, company). | The category belongs to a car (FR-066), because that is where the backend stores it. A driver tile can show the categories of the cars they drive. |
| D-7 | Only success states are drawn. | Rejections, failures and empty, loading, offline and error states are added (FR-005, FR-053). They follow the missing-screens list in the inventory (§7). |
| D-8 | Step numbers don't add up (3 vs 4 steps). | Four steps: tag tap, dashboard before, pump display, dashboard after. *Numbering replaced on 2026-12-07 by D-9 / R-2: 1 dashboard before, 2 fueling and pump display, 3 dashboard after, 4 payment; the tag tap starts the session.* |
| D-9 | The real UI (`screenshots/real_ui/`, 2026-12-07) restyles these screens with its own palette, font and layouts. | Fuel takes the real UI's look and keeps this spec's behavior. [design/screens.md §8](design/screens.md) lists what is built where they differ (R-1 to R-17). |
| D-10 | The real UI draws only the owner home; the driver home is "not drawn" (screens.md §7 #1). | Fuel home has an owner side and a driver side with a switch when both apply (FR-002, R-17, 2026-12-13). |

## API.md alignment (2026-12-07)

The backend team's reference, [API.md](API.md), replaces the routes and shapes in `contracts/rest-api.md` where they differ. The app follows it:

| # | API.md | What the app does |
|---|---|---|
| A-1 | `currentTankLevelLiters` on dashboard-after is the level **before** fueling. Dashboard-before takes the photo only. | The gauge is picked on step 1, kept with the open session on the phone (SQLite schema 2) and sent on step 3 (FR-045, R-6). |
| A-2 | Lists are paged: `{ items, nextCursor }`, `limit` 1–100. | Every list is read to the end, 100 a page, at most 20 pages. The resume check and the payment lookup read one page. |
| A-3 | The caller comes from the JWT: `/cars/me`, `/cars/me/driving`, `/car-ownerships/me`, `/driver-invitations/me/received` and `/me/sent`, `/owner-drivers/me`, `/ciro-fuel-transactions/me` and `/me/driven`, `/payment-verification/me`. Unknown body fields give 400. | No owner or driver id in any body. The invitation body is `{ driver, car }`. Steps send only API.md's fields (no odometer, D.T.E., `ocrRaw` or dashboard QR). |
| A-4 | The server sets the car `image`; no upload route. | The car form has no photo (FR-061). |
| A-5 | The category lives on the car ownership: `PATCH /car-ownerships/:id { category }`. | Adding a car with a category other than private PATCHes it after the car is created; a failed PATCH leaves it private. Changing it PATCHes the record (FR-066). |
| A-6 | No cancel route. | Cancel is local (FR-057). |
| A-7 | `manual-review-pending`; reasons `fuel-volume-exceeds-tank-space` and `manual-review-rejected`; invitation `expired`. | The result shows "waiting for the owner" and keeps polling; the new reasons and the expired invitation have texts. No manual-review request or owner screens. |
| A-8 | `failureReason` is admin only; payment failures are not told apart. | The unpaid banner shows for any failed payment (FR-055); the wallet-empty line on the result is gone. |
| A-9 | The QR code is the car's `nfcId`: up to 64 characters of `A-Z a-z 0-9 : _ -`. | `ciro-fuel:car:<id>` or a bare id is accepted; a hex-only id is upper-cased, anything else is sent as read (contracts/nfc-qr.md §2). |
| A-10 | The transaction carries `paymentVerificationId` and `amountHalalas`. | The result finds its payment in `/ciro-fuel-transactions/me/driven` by `paymentVerificationId`; amounts use `amountHalalas`. |

Open points for the backend team: ~~API.md's `nfcId` example has colons (`04:A2:...`) while the app reads tags as uppercase hex without separators, and nothing says the server normalizes it~~ (resolved for owner pairing: the app sends the tag in its own format and the server upper-cases it, B-26. Admin pairing with colons still wouldn't match: the server doesn't remove separators); the car response has no `ownerWalletCoversFullTank`, so the low-balance hint (FR-016) never shows; top-up (`/ciro-fuel-payment/*`) is not in API.md and is unchanged.

## Backend gaps

These are things the screens need that the backend in `ciro-app-backend-local/src/modules/ciro-fuel` doesn't offer today. Severity:
- **Blocking**: the named story can't ship without it.
- **Before release**: needed for security or correctness, even if the flow can be shown.
- **Later**: can wait.

### Security

| # | Gap | Needed for | Severity |
|---|---|---|---|
| G-01 | Only fueling sessions and the card checkout check who is signed in. The car, ownership category, invitation, owner-driver, fuel transaction, station and price calls take the owner or driver id from the request and check nothing. Anyone could read another owner's transactions, edit or delete their cars, accept an invitation for someone else, or change fuel prices and stations. These calls need to use the signed-in user, limit changes to the owner (or the invited driver for answers), and limit prices and stations to admins. | All stories | Before release |
| G-38 | ~~`GET /cars/driving` (B-05) returned `nfcId` and `gpsId` to drivers.~~ *Resolved 2026-12-16: the route no longer sends device ids; every route a driver can reach (`/cars/:id`, `/cars/me/driving`, `/cars/driving`, sessions, transactions, invitations, ownerships) leaves `nfcId` out. The app also keeps no part of a tag on a driven car. It still lists the car's other drivers.* | FR-069 | Done |

### Fueling session

| # | Gap | Needed for | Severity |
|---|---|---|---|
| G-02 | The dashboard steps accept only the photo. There is nowhere to send the odometer, D.T.E. or QR value read before fueling, the odometer and D.T.E. after, or the raw text each step read. The readings are lost after the session, and the owner can't see them. | FR-036, FR-081 | Blocking (P1 readings, P4 detail) |
| G-03 | There is no way to find the caller's open session. Coming back works only on the same phone. Tapping the tag again during your own open session returns "already active" without the session. | FR-056 | Before release |
| G-04 | A session can't be canceled. A driver who gives up, can't get the pump display read, or has a skip request declined blocks the car for everyone for 30 minutes. | FR-026, FR-032, FR-057 | Before release |
| G-05 | The code expires a session 30 minutes after its **last step**, but a code comment says 30 minutes after it **started**. This spec follows the code; please confirm. | FR-014 | Later |
| G-06 | A station is matched only within **10 m** of its single map point, and the first match is taken, not the nearest active station. 10 m is less than a phone's usual location error and smaller than a forecourt. An inactive station within 10 m blocks an active one nearby. | FR-011, FR-013 | Before release |
| G-07 | A step can't be redone once it is sent. A misread noticed later can be fixed only by starting a new session after a rejection. The fuel type is checked only at Finish, though it could be checked when the pump step is sent. | FR-042 | Later |
| G-08 | Nothing happens after a rejection or failed payment when the fuel is already in the car. There is no review, no override and no way for the owner to pay it anyway. This spec tells the driver to pay the station another way, so nothing is needed now. | FR-052 | Later |
| G-09 | Different problems come back as the same kind of error with English text only. For example, "car already has an active session", "station not active" and "no station within 10 m" are all the same conflict error. The app would have to match on the text. Errors need stable codes. | FR-008, FR-013 | Before release |
| G-10 | Pump prices are checked against one national price per fuel type. A station that charges differently will have every session rejected. | FR-042, FR-053 | Later (product) |
| G-34 | Skipping a dashboard step with the owner's permission doesn't exist yet. The backend team is building it; what the app needs is listed below. | FR-026, FR-031 to FR-034, FR-056, FR-081 | Before release (in progress) |
| G-35 | Starting a session takes only a tag id. `GET /cars/:qrCode` looks the car up by its tag id, and the car has a separate `qrCode` field that nothing uses. The QR fallback works only if the printed car QR code carries the tag id, or if starting a session also accepts the `qrCode` value. A QR code can be photographed and reused; the location and owner-or-driver checks still apply. | FR-015 | Before release |
| G-37 | Owners can't enter pump numbers. The app needs: a driver sends a pump entry request with the last camera frame; the owner lists it and either sends the liters, price per liter and total for the session's pump step, or declines; the driver can withdraw it; the session shows the waiting request and records that the numbers were entered by the owner, and when; the owner gets a push. An owner fueling their own car sends the numbers directly. | FR-038, FR-039 | Before release |

**G-34, what the app needs from the backend**:
- A driver can send a skip request for a dashboard step of their open session, with the last camera frame.
- The owner can list their waiting requests and approve or decline one. The driver can withdraw one.
- The session returns its waiting request and which steps were skipped, so the driver's screen and the resume flow (FR-056) can show them.
- An approved request moves the session past the step without readings. A skipped dashboard-after step still takes the tank level, and the session can still be finished.
- An owner fueling their own car can skip a dashboard step directly.
- The owner gets a push notification when a request arrives.
- A clear rule on whether a waiting request keeps the session from expiring.
- The transaction detail shows which steps were skipped and when they were approved.
- The pump display step isn't skipped. The owner enters its numbers instead, which is G-37.

### Payments and transactions

| # | Gap | Needed for | Severity |
|---|---|---|---|
| G-11 | Finishing a session doesn't return the fuel transaction, and there is no lookup from a session to its transaction. The driver can't get the payment status. | FR-050, FR-051 | Blocking (P1) |
| G-12 | There are no live updates or notifications when a payment status changes. The app has to check periodically. | FR-051 | Later |
| G-13 | A failed payment has no reason (not enough money vs. other errors). Nothing ever sets the *canceled* status. Retrying after the owner tops up isn't needed (FR-055). | FR-051, FR-052, FR-055 | Before release |
| G-14 | No notifications to the owner or to drivers. The skip request alert is part of G-34. Needed now: the payment-failed alert for not enough money (FR-055), and alerts when a driver's fueling is paid or rejected (FR-058). The owner also can't read a rejected session of their car, which the rejection alert opens. | FR-055, FR-058 | Before release |
| G-36 | Opening a session doesn't say whether the owner's wallet covers a full tank of the car's fuel type at the published price. The app needs a yes or no, without the balance. | FR-016 | Before release |
| G-15 | The payment to the station uses a test transfer with fixed placeholder card references. | P1 in production | Before release |
| G-16 | A fuel transaction doesn't include the price per liter, the car, driver or station names, or its evidence photos. The detail screen needs extra lookups, and some of those don't work (G-17, G-21). | FR-080, FR-081 | Blocking (P4) |
| G-17 | Evidence photos can be fetched only by the driver who took them. An owner can't see the photos of fuelings done by their drivers. | FR-081, FR-082 | Blocking (P4) |
| G-18 | The owner's history has no paging, sorting or filters. The app filters by car, driver, month and payment status itself at first, which works only while the whole history can be loaded at once. Drivers have no history at all. | FR-080 | Later |
| G-19 | There are no monthly totals. The app has to add up the full history itself. | FR-083 | Later |

### Cars

| # | Gap | Needed for | Severity |
|---|---|---|---|
| G-20 | The backend expects a link to an image that is already hosted, and has no car photo upload. The app uploads the photo with its existing file upload (`POST /chat/upload`, used for group photos), which returns a link, and sends that link. A car photo upload with its own size, type and access rules can come later. | FR-061 | Later |
| G-21 | Getting a car by its id doesn't work: the tag/QR lookup at the same address catches the request first. | FR-067, FR-056 | Before release |
| G-22 | ~~A tag can be paired only through an admin-style update. Owners can't pair one, and cars without a tag can't be fueled.~~ *Resolved 2026-12-16 (B-26): owners pair, replace and unpair the tag (`nfcId` on `POST /cars` and `PUT /cars/:id`, `DELETE /cars/:id/tag`); deleting a car releases its tag.* | FR-067, FR-069 | Done |
| G-23 | The same plate written in Arabic and in Latin letters counts as two plates, so one car can be registered twice. | FR-063 | Later |
| G-24 | Tank capacity has no minimum: 0 or a negative number is accepted, and fueling that car then fails. | FR-061 | Later |
| G-25 | Deleting a car doesn't check for an open session. Its transactions keep pointing at a car that no longer exists, so they lose its name and plate. | FR-065 | Before release |
| G-26 | Ownership category is free text (any value is accepted), stored apart from the car, allowed several times per car and not returned with the car. The private / family / business list exists in the backend but isn't used. | FR-066 | Before release |

### Drivers and invitations

| # | Gap | Needed for | Severity |
|---|---|---|---|
| G-27 | There is no list of the caller's own invitations, sent or received. The only list returns every invitation in the system. | FR-071, FR-072 | Blocking (P3) |
| G-28 | There is no list of the cars a user drives. | FR-075 | Blocking (P3) |
| G-29 | Removing a driver takes them off the owner's driver list but not off the car, so they can still fuel it. There is no way to remove a driver from one car. | FR-074 | Blocking (P3) |
| G-30 | Sending an invitation doesn't check that the sender owns the car, or that the invited user isn't the owner. An old invitation for the same owner, driver and car blocks a new one until it is deleted. Invitations never expire. | FR-070, FR-073 | Before release |
| G-31 | No notification when an invitation is sent or answered. | FR-072 | Later |

### Stations and prices

| # | Gap | Needed for | Severity |
|---|---|---|---|
| G-32 | The station list includes inactive stations and has no "near me" search or paging. | FR-085 | Later |
| G-33 | If prices haven't been set, the price call fails with a server error instead of a clear "not available". | FR-084 | Later |

### Out of Scope

- Reading fuel or temperature gauges with the camera. This is a possible later enhancement; for now, the driver picks the gauge position.
- Drivers typing or correcting any value the camera reads. The owner may type only the pump numbers, and only in a pump entry (FR-039). Dashboard values are never typed.
- Review of unreadable steps by Ciro admins.
- Skipping the pump display step.
- Placing car QR codes, and managing stations or published prices, in the app. Only Ciro admins do this. (Owners pair tags: FR-069.)
- Typing a car tag id or QR code by hand.
- Spending limits, per-driver budgets, and approval by the owner before each payment. The owner answers only requests about an unreadable step (FR-031 to FR-039).
- Notifications for invitations (G-31), live payment status updates (G-12), and notifications to drivers. Owner alerts for skip and pump entry requests (FR-033), failed payments for not enough money (FR-055), and driver fuelings that are paid or rejected (FR-058) are in scope.
- Showing drivers the owner's wallet balance. A later version may show drivers the owner's remaining balance; for now they get only the low-balance hint (FR-016).
- Retrying a failed payment after the owner tops up.
- A driver's own fueling history (G-18).
- Bank card details on the receipt (bank logos, card network marks, card numbers).
- Refunds and disputes.
- Dark mode.

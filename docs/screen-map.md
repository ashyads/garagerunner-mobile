# Screen map: FurrCrew mobile → GarageRunner mobile

The app started as a copy of the FurrCrew partner app (`furrpartner-mobile`).
This maps each FurrCrew screen to its GarageRunner equivalent from the web
dashboard (`garagerunner-dashboard/src/config/navigation.ts`), and says what
has to happen to it.

**Keep** = same screen, new words/fields. **Rework** = same idea, different
data. **New** = no FurrCrew screen to start from. **Drop** = no GarageRunner
equivalent.

## Progress

Built the GarageRunner way (dashboard features, FurrCrew mobile UI kit),
on the dashboard's sample data (`assets/data/garage_sample.json`, from
`tool/sample_data/export.sh`) until the FastAPI backend serves it:

- [x] Menu: the dashboard's mobile menu (workspace card, check-in, New Job
  Card / New Customer, grouped sections, role filtering, footer tiles)
- [x] Bottom tabs: Today · Job Board · Customers · Checkout · Menu
- [x] Today: greeting, check-in pill, four key numbers, mobile Job Board
  (stage tabs, next-step buttons, move sheet, undo)
- [x] Job Board / Job Cards list, Create / Edit Job Card (sample data, in memory)
- [x] Estimate drawer on Estimate Ready (send on WhatsApp)
- [x] Customers: list, profile (overview, activity, vehicles), new / edit customer
- [x] All Vehicles: list, vehicle page (profile, insurance, records, job cards)
- [x] Checkout: customer bill and workshop use on the workshop's records (invoices kept on the phone for now)
- [x] Invoices: list, receipts, invoice and receipt views on the workshop's bills (kept on the phone for now)
- [x] Returns, Payments
- [x] Master Inventory (list, item detail, New / Edit Product)
- [x] Batch Ledger (also opened as Inventory Report, as on the web)
- [x] Suppliers (list, supplier detail, New / Edit Supplier)
- [x] Purchase Orders (list, PO detail, New / Edit PO, share with supplier, PO PDF)
- [x] GRN (list, GRN detail, New GRN from a PO or direct, drafts, supplier payments, GRN PDF and labels; Scan GRN not yet)
- [ ] Reports, Staff, Services, Refer & Earn, Settings, Help

Unbuilt screens open a "being built" placeholder.

## Menu (web sidebar → mobile drawer)

| GarageRunner (dashboard) | FurrCrew mobile today | Action | Notes |
|---|---|---|---|
| **Today** (`/`) | Home (`home_screen.dart`) | Rework | Dashboard KPIs: cars in workshop, jobs by status, today's collections. |
| **Workshop → Job Board** (`/job-cards`) | Calendar (`calendar/`), Appointments (`appointments/`) | **New** (core) | The heart of the garage app: job cards by status, create/edit job card, estimate (send on WhatsApp), assign mechanic. Appointment detail/new flow is the closest starting point. |
| Workshop → Appointments (`/schedule`, *Soon* on web) | Calendar | Keep for later | Web hasn't built it yet; keep the calendar behind it until it lands. |
| **Customers → All Customers** (`/customers`) | All Clients (`clients_screen.dart`, `client_detail_screen.dart`) | Keep | Rename Client → Customer; keep advances, dues, addresses, merge. |
| **Customers → All Vehicles** (`/vehicles`) | All Pets (`pets_screen.dart`, `pet_detail_screen.dart`) | Rework | Pet → Vehicle: registration no., make/model (`vehicleModels.ts`), fuel, odometer, VIN. Pet transfer → vehicle ownership transfer. |
| **POS → Checkout** (`/checkout`) | Checkout (`checkout/`) | Rework | Bill a job card (parts + labour, GST) instead of pet services. Remove FurrCrew-app prepay and the "FurrCrew" payment mode/channel. |
| POS → Invoices (`/billing`) | Invoices (`invoices/`) | Keep | Swap pet card on receipts for vehicle + job card. |
| POS → Returns (`/returns`) | Returns (`returns/`) | Keep | Sales return + return to supplier (RTV) already match. |
| POS → Payments (`/payments`) | — (client money sheets only) | New | Collections, dues, advances, refunds, cash closing. |
| **Inventory** (Master, Report, Batch Ledger, Suppliers, POs, GRN) | All six built (Scan GRN not yet) | New | Spare parts. Same six entries already in the mobile menu. |
| **Workspace → Reports** (`/reports`) | Placeholder | New | |
| Workspace → Staff Management (`/settings/users`) | Staff / roles in Settings | Keep | Roles become Owner / Workshop manager / Mechanic / Service advisor. |
| Workspace → Service Management (`/services`) | Service sheets | Rework | Labour rate card with SAC codes instead of grooming services. |
| Refer & Earn (`/refer`) | — | New | |
| Settings (`/settings`, Garage Settings, Security, Staff profile) | Settings (profile, roles, tax, attendance) | Keep | Business → Garage settings. Attendance check-in/out matches the web's. |
| Help Center (`/help`) | Placeholder | Keep | |

## FurrCrew-only screens to drop

| FurrCrew | Why |
|---|---|
| IPD → Ward, All Patients | Vet in-patient care. |
| Enquiries | Not in the GarageRunner sidebar. |
| Workspace → Dashboard, Treatment Plans | Vet-specific. |
| Labs & Reports → Lab Requests, Report Templates | Vet-specific. |
| FurrCrew (Others) | FurrCrew consumer-app page. |

## Bottom tabs

FurrCrew: Home · Calendar · Clients · Checkout · Menu.
Proposed: **Today · Job Board · Customers · Checkout · Menu**, matching the
web's most-used pages for front-desk staff.

## Cross-cutting

- **Backend.** The app still calls the FurrCrew dev API
  (`lib/core/api/api_config.dart`). The GarageRunner dashboard has no live
  backend yet: it runs on sample data (`src/data/*.ts`) and a demo login, with
  `https://api.garagerunner.com` named in `src/constants/api.ts`. Each screen
  above moves to the GarageRunner API once those endpoints exist.
- **Sign-in.** FurrCrew uses phone + OTP; the dashboard uses email + password.
- **Pet wording and icons.** Paw icons, "pet", "client", "groomer" copy run
  through clients, checkout, appointments and settings; they go screen by
  screen with the rework above.
- **Done already:** app name, Dart package (`garagerunner_mobile`),
  Android/iOS IDs (`com.garagerunner.mobile`), launcher icons, logo, login
  copy, permission prompts. The colour theme was already shared with the
  dashboard.

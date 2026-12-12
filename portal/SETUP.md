# BD Incentive Portal: setup (about 5 minutes, free)

The portal is a Google Apps Script web app. BDs, CLs and RHs open it with their @impactguru.com Google login. No Claude account is needed.
Super Admins keep using the Command Center in claude.ai. Its "Publish to BD portal" button copies the month's final figures into a private Google Sheet, and the portal shows each person only their own rows.

## 1. Sheet (done once)
1. Create an empty Google Sheet, e.g. "BD Incentive Portal Data". Share it with nobody.
2. In the Command Center, open Command Center, then Export, then press **Publish to BD portal**. Paste the sheet link when asked.
   This creates the tabs M_<month>, Access, Announcements and Meta.
3. In the **Access** tab, add one row per person:
   - Email: their @impactguru.com address
   - Role: BD, CL, RH or Admin
   - Sees: BD ID for a BD, the CL's name for a CL, the RH's name for an RH. Leave it blank for Admin.
   Names must match the CL and RH columns in the M_<month> tab exactly.

## 2. Portal (done once)
1. Open the sheet, then **Extensions → Apps Script**.
2. Replace the contents of Code.gs with portal/Code.gs. Put the sheet's ID (the part of the link between /d/ and /edit) in `SHEET_ID`.
3. Click **+ → HTML**, name the file `Index` (exactly), and paste in portal/Index.html.
4. Click **Deploy → New deployment → Web app**:
   - Execute as: **Me**
   - Who has access: **Anyone within impactguru.com**
   Click Deploy and approve the permission prompt. Google asks you to allow the script to read the sheet as you.
5. Copy the web app URL and share it with the team, e.g. on WhatsApp. It works on phones.

## 3. Every month
- Sync in the Command Center. After each sync or edit, the portal sheet updates by itself within about 15 seconds. **Publish to BD portal** forces an update.
- The portal caches figures for 5 minutes, so a change can take up to 5 minutes to appear.
- To update the portal code later, open Deploy → Manage deployments → Edit → New version. Do not create a new deployment, because that changes the URL.

## Limits
- Google runs about 30 portal requests at the same moment. If more people open it in the same second, some wait a few seconds.
- Announcements show as text only. Photos and videos stay in the Command Center.
- Contest results per person are not on the portal yet.

# Putting the class study site online

Two parts: about 10 minutes at home on your own, then about 15 minutes at school with your teacher.
The site lives on **GitHub Pages**: free, uses `https://`, and works from school and home. Your teacher's
classroom site just links to it.

You need three files from the `class-study-site` folder: `index.html`, `config.js` and `setup.sql`.

Before Part B, your teacher should already have said yes (see "Ask your teacher first" in the class site plan).

---

## Part A: at home, put the site up (you, about 10 minutes)

Anyone age 13 or older can have a GitHub account.

1. Go to **github.com** and sign up.
   - Pick a username that **isn't your real name**. It shows up in the site's address
     (`https://USERNAME.github.io/...`).
2. Top right **+** → **New repository**.
   - Name: `class-study-site`
   - Choose **Public** (Pages is free for public repositories; the files hold no secrets).
   - Tick **Add a README file** → **Create repository**.
3. **Add file** → **Upload files** → drag in `index.html`, `config.js` and `setup.sql` → **Commit changes**.
4. **Settings** → **Pages** (left side).
   - Source: **Deploy from a branch**. Branch: **main**, folder **/ (root)** → **Save**.
   - After a minute or two the page shows your site's address:
     `https://USERNAME.github.io/class-study-site/`
5. Open that address. The course works, and the account screens say **Test mode**. That's expected:
   it isn't connected yet. **Don't share the link yet.**

---

## Part B: at school, connect the database (your teacher, with you, about 15 minutes)

Your teacher owns this part. It's their account, so an adult is in charge of the class's data.

### 1. Make the Supabase account and project (teacher)

1. Go to **supabase.com** → **Start your project** → sign up.
2. **New project**.
   - Name: `class-study-site`
   - Database password: click **Generate a password** and save it somewhere. The site never needs it.
   - Region: a **US East** one.
   - Plan: **Free**.
3. Wait a couple of minutes while it sets up.

### 2. Run the setup file (teacher)

1. Left side: **SQL Editor** → **New query**.
2. Open `setup.sql` (on GitHub: click the file, then the **Copy raw file** button, or open it in Notepad), paste it all into the query box, and press **Run**.
3. The result says: `Setup done. Now run: select set_class_code('YOUR-CODE');`
4. Make up a class code (at least 6 characters, e.g. `CYBER-2027`), replace the old query with
   this line, and press **Run**:
   ```sql
   select set_class_code('CYBER-2027');
   ```
   The result shows the code students will type.

### 3. Copy two values into the site (teacher reads them, you paste them)

1. In Supabase, click **Connect** at the top of the project (or **Project Settings** → **API Keys**).
2. Copy:
   - the **Project URL** (looks like `https://abcdefgh.supabase.co`)
   - the **publishable key** (starts with `sb_publishable_`; older screens call it the **anon public** key)
3. **Never copy the secret key or the `service_role` key.** Those unlock everything and must never go on a website.
4. On GitHub, open `config.js` → the pencil icon (**Edit**) → paste the two values between the quotes:
   ```js
   window.SITE_CONFIG = {
     supabaseUrl: "https://abcdefgh.supabase.co",
     supabaseKey: "sb_publishable_..."
   };
   ```
   → **Commit changes**. Wait about a minute.

### 4. Check it works (both of you)

1. Open the site address and reload. The **Test mode** notes are gone.
2. **Sign in** (bottom of the sidebar, or the person icon on a phone) → **Join your class** → type the class code → pick a nickname → save the passphrase → **Create account**.
3. Do part of a lesson. The sidebar should say **Saved to your account**.
4. Teacher, in the SQL Editor:
   ```sql
   select * from list_students();
   ```
   Your nickname shows up. That's the whole connection working.

If something's wrong, the site says what:

| The site says | Fix |
|---|---|
| "The site's connection key is wrong" | Re-copy the **publishable** key into `config.js` |
| "Can't reach the class site" | Re-copy the **Project URL** (no spaces, starts with `https://`) |
| "The class site isn't set up yet" | Run the `set_class_code` line from step 2 |
| Still says Test mode | `config.js` wasn't committed, or GitHub hasn't updated yet. Wait a minute, then press Ctrl+F5 |

### 5. Go live slowly

Try it with 2 or 3 classmates for a few days first. Then the teacher adds a link to `https://USERNAME.github.io/class-study-site/` on his classroom site and shares the class code with the class.
(A link, not an embedded frame: embedded, some browsers keep logins and progress separately or drop them.)

---

## Teacher commands (Supabase → SQL Editor, one line, Run)

| To do this | Run |
|---|---|
| See all nicknames | `select * from list_students();` |
| Student forgot their passphrase | `select reset_passphrase('their nickname');` then give them the new one in person |
| Change the class code | `select set_class_code('NEW-CODE');` (existing accounts keep working) |
| Remove a student and their progress | `select remove_student('their nickname');` |

## Good to know

- **Free projects pause after about a week with no visits**, e.g. over school breaks. Supabase emails the
  teacher. To wake it, open the project in Supabase and click **Restore**. Nothing is lost.
- **Updating the site later:** on GitHub, **Add file** → **Upload files** → drop in the new `index.html` → **Commit**.
  Never replace `config.js`, because it holds the connection.
- Running `setup.sql` again (e.g. after an update) is safe. It never deletes student accounts or progress.
- The site stores a nickname, a scrambled passphrase and study progress. No emails, no real names.
  The privacy page on the site explains it in plain words.

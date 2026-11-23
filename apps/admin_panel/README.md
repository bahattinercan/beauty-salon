# Admin Panel

Next.js dashboard for platform administrators. It provides tenant and user management, appointment
oversight, review moderation, service category management, and platform settings.

![Admin panel review management screen with search and filters](../../docs/media/admin-panel-reviews.png)

## Tech stack

Next.js 16 · React · TypeScript · Tailwind CSS · Recharts.

## Run locally

Start the API first, then configure the panel's API URL in `.env.local`:

```dotenv
NEXT_PUBLIC_API_URL=http://localhost:3000/api/v1
```

```bash
npm install
npm run dev -- -p 3001
```

Open [http://localhost:3001](http://localhost:3001). See the [admin panel guide](../../docs/admin-panel/README.md)
for routes, behavior, and project-specific setup notes.

import { signUp } from "@/app/actions";
import { Banner, Card, Page, SqlBlock, buttonClass, inputClass } from "@/components/ui";

type Props = { searchParams: Promise<{ error?: string }> };

export default function SignUpPage(props: Props) {
  return (
    <Page title="Sign up" subtitle="Creates a new row in the users table.">
      <SignUpForm {...props} />
    </Page>
  );
}

async function SignUpForm({ searchParams }: Props) {
  const { error } = await searchParams;
  return (
    <>
      {error && <Banner kind="error">{error}</Banner>}
      <Card title="New account">
        <form action={signUp} className="flex max-w-sm flex-col gap-3">
          <input name="username" placeholder="Username" required maxLength={50} className={inputClass} />
          <input name="email" type="email" placeholder="Email" required maxLength={255} className={inputClass} />
          <input name="password" type="password" placeholder="Password" required className={inputClass} />
          <div>
            <button className={buttonClass}>Create account</button>
          </div>
        </form>
      </Card>
      <Card title="What runs when you submit">
        <p className="mb-2 text-sm text-zinc-500">
          The password is never stored. It is hashed with PBKDF2-SHA256 (120,000 iterations, random salt) and only the
          hash is saved. The UNIQUE constraints on username and email reject duplicates, and a CHECK constraint
          validates the email format.
        </p>
        <SqlBlock
          sql={`INSERT INTO users (username, email, password_hash)\nVALUES ($1, $2, $3)\nRETURNING user_id, username, email, created_at`}
        />
      </Card>
    </>
  );
}

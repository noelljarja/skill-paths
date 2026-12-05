defmodule SkillPaths.Profiles.Pin do
  @moduledoc """
  Hashing and checking profile PINs.

  A PIN is 4 to 8 digits. Only a salted PBKDF2-HMAC-SHA256 hash is stored
  (`pbkdf2-sha256$<iterations>$<salt>$<hash>`), using OTP's `:crypto`, so
  no extra dependency. A short PIN has few possible values, so the hash
  alone can't make guessing hard: the lockout in `SkillPaths.Profiles`
  (a pause after a few wrong tries) is what does. The hash keeps the PIN
  itself out of the database and logs.
  """

  @format ~r/^\d{4,8}$/
  @salt_bytes 16
  @key_bytes 32
  @default_iterations 600_000

  @doc "True for 4 to 8 digits."
  @spec valid_format?(term()) :: boolean()
  def valid_format?(pin), do: is_binary(pin) and pin =~ @format

  @doc "A new salted hash of `pin`."
  @spec hash(String.t()) :: String.t()
  def hash(pin) do
    salt = :crypto.strong_rand_bytes(@salt_bytes)
    iterations = iterations()
    key = derive(pin, salt, iterations)
    Enum.join(["pbkdf2-sha256", iterations, Base.encode64(salt), Base.encode64(key)], "$")
  end

  @doc "True when `pin` matches `stored`. Compares in constant time."
  @spec verify(String.t(), String.t()) :: boolean()
  def verify(pin, stored) when is_binary(pin) and is_binary(stored) do
    with ["pbkdf2-sha256", iterations, salt, key] <- String.split(stored, "$"),
         {iterations, ""} <- Integer.parse(iterations),
         {:ok, salt} <- Base.decode64(salt),
         {:ok, key} <- Base.decode64(key) do
      Plug.Crypto.secure_compare(derive(pin, salt, iterations), key)
    else
      _ -> false
    end
  end

  def verify(_pin, _stored), do: false

  @doc """
  A short value that changes whenever the PIN does (each hash has a new
  salt). The session keeps it for unlocked profiles, so setting a new PIN
  locks every browser that unlocked the old one.
  """
  @spec fingerprint(String.t()) :: String.t()
  def fingerprint(stored), do: :sha256 |> :crypto.hash(stored) |> binary_part(0, 12) |> Base.url_encode64()

  defp derive(pin, salt, iterations), do: :crypto.pbkdf2_hmac(:sha256, pin, salt, iterations, @key_bytes)

  defp iterations do
    :skill_paths |> Application.get_env(__MODULE__, []) |> Keyword.get(:iterations, @default_iterations)
  end
end

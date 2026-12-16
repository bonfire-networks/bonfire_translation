defmodule Bonfire.Translation.DeepL do
  @moduledoc """
  Translation adapter for DeepL.

  ## Configuration

      config :bonfire_translation, Bonfire.Translation.DeepL,
        api_key: "your-api-key"

  The key (the user's, else the instance's) goes with each request rather than through the `deepl` library, which only reads one global key (`Application.get_env(:deepl, :api_key)`), so setting a user's key there let others' translations use it.
  """

  @behaviour Bonfire.Translation.Behaviour

  use Bonfire.Common.Utils
  alias Bonfire.Common.Settings

  @impl true
  def translation_adapter, do: __MODULE__

  @impl true
  def translate(text, target_lang, opts) do
    translate(text, nil, target_lang, opts)
  end

  @impl true
  def translate(text, source_lang, target_lang, opts) do
    opts =
      opts
      |> normalize_opts()
      |> maybe_add_source_lang(source_lang)

    target_lang = normalize_lang_code_for_api(target_lang)

    do_translate(text, target_lang, opts)
  end

  @impl true
  def translate_batch(texts, source_lang, target_lang, opts) do
    opts =
      opts
      |> normalize_opts()
      |> maybe_add_source_lang(source_lang)

    target_lang = normalize_lang_code_for_api(target_lang)

    Enum.reduce_while(texts, {:ok, []}, fn text, {:ok, acc} ->
      case do_translate(text, target_lang, opts) do
        {:ok, translated} -> {:cont, {:ok, acc ++ [translated]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp do_translate(text, target_lang, opts) do
    case post_translate(text, target_lang, opts) do
      {:ok, %{"translations" => [%{"text" => translated} | _]}} ->
        {:ok, translated}

      {:ok, %{"message" => error}} ->
        {:error, error}

      {:error, _} = error ->
        error
    end
  end

  @impl true
  def detect_language(text, opts) do
    case post_translate(text, "EN", opts) do
      {:ok, %{"translations" => [%{"detected_source_language" => lang} | _]}} ->
        {:ok, %{language: normalize_lang_code(lang), confidence: 1.0}}

      {:error, _} = error ->
        error
    end
  end

  @impl true
  def supported_languages(opts) do
    case request(:get, "/v2/languages?type=source", "", opts) do
      {:ok, languages} ->
        # DeepL returns flat list, all languages can translate to all others
        codes =
          Enum.map(languages, fn %{"language" => code} ->
            normalize_lang_code(code)
          end)

        normalized =
          Enum.map(languages, fn %{"language" => code, "name" => name} ->
            %{
              code: normalize_lang_code(code),
              name: name,
              targets: codes -- [normalize_lang_code(code)]
            }
          end)

        {:ok, normalized}

      {:error, _} = error ->
        error
    end
  end

  @impl true
  def supports_pair?(source_lang, target_lang, opts) do
    case supported_languages(opts) do
      {:ok, languages} ->
        source = normalize_lang_code(source_lang)
        target = normalize_lang_code(target_lang)

        Enum.any?(languages, fn lang ->
          lang.code == source and target in lang.targets
        end)

      _ ->
        false
    end
  end

  @impl true
  def available?(opts) do
    config = Settings.get(__MODULE__, [], opts)
    not is_nil(config[:api_key])
  end

  # Normalize language code to lowercase ISO 639-1
  defp normalize_lang_code(code) when is_binary(code) do
    code |> String.downcase() |> String.slice(0, 2)
  end

  defp normalize_lang_code(code), do: code

  # DeepL expects uppercase language codes
  defp normalize_lang_code_for_api(code) when is_binary(code) do
    String.upcase(code)
  end

  defp normalize_lang_code_for_api(code), do: code

  # Normalize our common options to DeepL-specific options
  defp normalize_opts(opts) do
    opts
    |> Keyword.delete(:format)
    |> maybe_add_tag_handling(opts[:format])
  end

  defp maybe_add_tag_handling(opts, :html), do: Keyword.put(opts, :tag_handling, "html")
  defp maybe_add_tag_handling(opts, "html"), do: Keyword.put(opts, :tag_handling, "html")
  defp maybe_add_tag_handling(opts, _), do: opts

  defp maybe_add_source_lang(opts, nil), do: opts

  defp maybe_add_source_lang(opts, source_lang) do
    Keyword.put(opts, :source_lang, normalize_lang_code_for_api(source_lang))
  end

  # the request fields DeepL's translate takes (as `Deepl.Translator.TranslateRequest` lists them), so other opts (`current_user:`, …) stay out of the body
  @translate_fields [
    :source_lang,
    :context,
    :show_billed_characters,
    :split_sentences,
    :preserve_formatting,
    :formality,
    :model_type,
    :glossary_id,
    :tag_handling,
    :outline_detection,
    :non_splitting_tags,
    :splitting_tags,
    :ignore_tags
  ]

  defp post_translate(text, target_lang, opts) do
    body =
      opts
      |> Keyword.take(@translate_fields)
      |> Map.new()
      |> Map.put(:text, List.wrap(text))
      |> Map.put(:target_lang, target_lang)
      |> Map.reject(fn {_key, val} -> is_nil(val) or val == [] end)
      |> Jason.encode!()

    request(:post, "/v2/translate", body, opts)
  end

  defp request(method, path, body, opts) do
    with {:ok, api_key} <- api_key(opts),
         {:ok, %{status: status, body: response}} <-
           Bonfire.Common.HTTP.request(method, api_base_url(api_key) <> path, body, [
             {"accept", "application/json"},
             {"content-type", "application/json"},
             {"authorization", "DeepL-Auth-Key " <> api_key}
           ]) do
      response(status, response)
    end
  end

  # as `Deepl.base_url!/0`: free-plan keys end in ":fx"
  defp api_base_url(api_key) do
    if String.ends_with?(api_key, ":fx"),
      do: "https://api-free.deepl.com",
      else: "https://api.deepl.com"
  end

  # as `Deepl.HTTPHelper.response/2`
  defp response(200, body), do: decode(body)

  defp response(status, body) when status in 400..599 do
    message =
      case decode(body) do
        {:ok, %{"message" => message}} -> message
        _ -> inspect(body)
      end

    {:error, "[#{status}] " <> message}
  end

  defp response(status, _body), do: {:error, "Unexpected response status: #{status}"}

  defp decode(body) when is_binary(body), do: Jason.decode(body)
  defp decode(body) when is_map(body) or is_list(body), do: {:ok, body}

  # the user's key, else the instance's (`get_secret/4`), read for this request only
  defp api_key(opts) do
    # no `[]` default as before: a secret read gives a `Secret` or the default, and only `nil` reveals to nothing
    case Settings.declare_and_get(
           [
             category: :translation,
             order: 1,
             name: l("DeepL API Key"),
             description:
               l("Enter your API key for DeepL, if using DeepL as a translation service"),
             scopes: [:user, :instance],
             type: :string
           ],
           [Bonfire.Translation.DeepL, :api_key],
           nil,
           type: :secret,
           current_user: current_user(opts)
         )
         |> Bonfire.Common.Secret.reveal() do
      api_key when is_binary(api_key) and api_key != "" -> {:ok, api_key}
      _ -> {:error, :no_api_key}
    end
  end
end

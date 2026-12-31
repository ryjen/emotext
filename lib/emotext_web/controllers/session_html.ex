defmodule Emotext.Web.SessionHTML do
  use Emotext.Web, :html
  import Phoenix.HTML.Form

  embed_templates "session_html/*"

  def render(template, assigns) do
    Phoenix.View.render(__MODULE__, template, assigns)
  end
end

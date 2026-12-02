defmodule WaveDashboardWeb.HomeLive do
  use WaveDashboardWeb, :live_view

  import WaveDashboardWeb.Layouts, only: [wave_logo: 1]

  alias WaveDashboard.{Clock, Deadline}
  alias Phoenix.LiveView.JS

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Deadline.subscribe()
      Clock.tick_next_minute(:tick)
    end

    {:ok,
     socket
     |> assign(
       deadline_error: nil,
       draft: nil,
       preview?: Application.get_env(:wave_dashboard, :preview_mode, false)
     )
     |> assign_now()
     |> assign_deadline()}
  end

  @impl true
  def handle_info(:deadline_changed, socket), do: {:noreply, assign_deadline(socket)}

  def handle_info(:tick, socket) do
    Clock.tick_next_minute(:tick)
    {:noreply, assign_now(socket)}
  end

  @impl true
  def handle_event("save_deadline", %{"label" => label, "end_date" => end_date}, socket) do
    case Deadline.save(label, end_date) do
      {:ok, _deadline} ->
        {:noreply, assign(socket, deadline_error: nil, draft: nil)}

      {:error, message} ->
        {:noreply,
         assign(socket, deadline_error: message, draft: %{label: label, end_date: end_date})}
    end
  end

  def handle_event("reset_deadline", _params, socket) do
    case Deadline.reset() do
      :ok ->
        {:noreply, assign(socket, deadline_error: nil, draft: nil)}

      {:error, _reason} ->
        {:noreply, assign(socket, deadline_error: "Could not reset the deadline")}
    end
  end

  defp assign_deadline(socket), do: assign(socket, deadline: Deadline.load())

  defp assign_now(socket), do: assign(socket, local_now: Clock.to_local(DateTime.utc_now()))

  @impl true
  def render(assigns) do
    ~H"""
    <div class="page">
      <header class="topbar">
        <span class="brand"><.wave_logo /> ahri.wave</span>
      </header>

      <p :if={@preview?} class="banner" role="status">Preview / sample data, not live ahri.</p>
      <main class="dashboard-grid">
        <.deadline :if={is_struct(@deadline, Deadline)} deadline={@deadline} now={@local_now} />
        <.deadline_form deadline={@deadline} draft={@draft} error={@deadline_error} />
      </main>
    </div>
    """
  end

  attr :deadline, :any, required: true
  attr :draft, :map, required: true
  attr :error, :string, required: true

  defp deadline_form(assigns) do
    assigns =
      assign(assigns,
        values:
          assigns.draft ||
            case assigns.deadline do
              %Deadline{} = deadline ->
                %{label: deadline.label, end_date: Date.to_iso8601(deadline.end_date)}

              _none ->
                %{label: "", end_date: ""}
            end
      )

    ~H"""
    <details
      class="deadline-editor"
      id={"deadline-editor-#{:erlang.phash2(@deadline)}"}
      open={@deadline in [:missing, :corrupt]}
      phx-mounted={JS.ignore_attributes(["open"])}
    >
      <summary>{if @deadline == :missing, do: "Set a deadline", else: "Edit deadline"}</summary>
      <p :if={@deadline == :corrupt} class="banner banner-error" role="alert">
        Saved deadline data is corrupt. Create a new deadline or reset it.
      </p>
      <p :if={@error} class="form-error" role="alert">{@error}</p>
      <form phx-submit="save_deadline" class="deadline-form">
        <label class="visually-hidden" for="deadline-label">Label</label>
        <input
          id="deadline-label"
          type="text"
          name="label"
          value={@values.label}
          placeholder="Label (e.g., Sprint 1)"
        />
        <label class="visually-hidden" for="deadline-end-date">End date</label>
        <input id="deadline-end-date" type="date" name="end_date" value={@values.end_date} />
        <button type="submit" class="button">Set deadline</button>
        <button
          :if={@deadline != :missing}
          type="button"
          class="button button-danger"
          phx-click="reset_deadline"
        >
          Clear
        </button>
      </form>
    </details>
    """
  end

  attr :deadline, Deadline, required: true
  attr :now, NaiveDateTime, required: true

  defp deadline(assigns) do
    today = NaiveDateTime.to_date(assigns.now)
    {total, elapsed, remaining} = Deadline.days(assigns.deadline, today)

    assigns =
      assign(assigns,
        today: today,
        total: total,
        elapsed: elapsed,
        remaining: remaining,
        expired?: Deadline.expired?(assigns.deadline, today),
        minutes_left: Deadline.minutes_left(assigns.deadline, assigns.now)
      )

    ~H"""
    <section class={["card", "deadline", @expired? && "deadline-expired"]}>
      <div class="card-header">
        <h2 class="card-title">{@deadline.label}</h2>
        <span class="card-detail">ends {Calendar.strftime(@deadline.end_date, "%a %d %b")}</span>
      </div>
      <div class="deadline-body">
        <div class="countdown">
          <span :if={!@expired?} class="countdown-value">
            <span>{div(@minutes_left, 60)}<span class="unit">h</span></span>
            <span>{@minutes_left |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")}<span class="unit">m</span></span>
          </span>
          <span :if={@expired?} class="countdown-value">Passed</span>
          <span class="countdown-caption">
            <span :if={!@expired?} class="sep">
              <span>{@remaining} {if @remaining == 1, do: "day", else: "days"} left</span>
              <span>day {@elapsed} of {@total}</span>
            </span>
          </span>
        </div>
        <div class="deadline-grid" role="img" aria-label={"Day #{@elapsed} of #{@total}"}>
          <div :for={block <- Deadline.grid(@deadline, @today)} class="deadline-week">
            <div
              :for={{date, kind} <- block}
              class={["deadline-day", Atom.to_string(kind)]}
              title={Date.to_iso8601(date)}
            >
            </div>
          </div>
        </div>
      </div>
    </section>
    """
  end
end

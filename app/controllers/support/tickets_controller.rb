# Lists, opens, and closes support tickets scoped to the current tenant/user.
class Support::TicketsController < Support.parent_controller.constantize
  layout -> { Support.layout }

  before_action { instance_exec(&Support.authenticate) }
  before_action { head :unauthorized unless support_user }
  before_action :set_ticket, only: [:show, :update]

  helper_method :support_user, :support_tenant

  # GET /tickets
  def index
    @tickets = tickets.order(created_at: :desc)
  end

  # GET /tickets/:id
  def show
  end

  # GET /tickets/new
  def new
    @ticket = Support::Ticket.new
  end

  # POST /tickets
  def create
    @ticket = Support::Ticket.new(params.expect(ticket: [:subject, :body]).merge(user: support_user, tenant: support_tenant))
    if @ticket.save
      redirect_to ticket_path(@ticket), notice: "Ticket opened."
    else
      render :new, status: :unprocessable_entity
    end
  end

  # PATCH /tickets/:id
  def update
    @ticket.update!(params.expect(ticket: [:status]))
    redirect_to ticket_path(@ticket), notice: "Ticket #{@ticket.status}."
  end

  private

  # @return [ActiveRecord::Base, nil]
  def support_user = @support_user ||= instance_exec(&Support.current_user)

  # @return [ActiveRecord::Base, nil]
  def support_tenant = @support_tenant ||= instance_exec(&Support.current_tenant)

  def tickets = Support::Ticket.visible_to(tenant: support_tenant, user: support_user)

  def set_ticket
    @ticket = tickets.find(params[:id])
  end
end

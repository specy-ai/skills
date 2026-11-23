// written by an agent (specy:domain-stubs)
// orders.stubs/NotificationService.notifyCustomer.ts
// Stands in for NotificationService.notifyCustomer(customerId, message), described by NotificationPort:
// the domain does not implement the notification channel.
// Decides: a call naming a customer the state does not hold cannot be delivered, and fails the step
// (service-failure). It does not refuse a suspended or closed customer: the model does not say an
// unreachable customer undoes the step, so the stub leaves that to the model's owner.
import type { NotificationService_notifyCustomer } from '../orders.stub-types.ts';

const notifyCustomer: NotificationService_notifyCustomer = (args, ctx) => {
    if (ctx.state.get('Customer', args.customerId) === null) ctx.fail('No customer to notify');
};
export default notifyCustomer;

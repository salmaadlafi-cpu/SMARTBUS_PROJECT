const { DataTypes } = require('sequelize');

module.exports = (sequelize) => {
  return sequelize.define(
    'Subscription',
    {
      id: {
        type: DataTypes.UUID,
        defaultValue: DataTypes.UUIDV4,
        primaryKey: true,
      },
      userId: {
        type: DataTypes.STRING(120),
        allowNull: false,
        field: 'user_id',
      },
      stripeCustomerId: {
        type: DataTypes.STRING(120),
        allowNull: true,
        field: 'stripe_customer_id',
      },
      stripeSubscriptionId: {
        type: DataTypes.STRING(120),
        allowNull: true,
        field: 'stripe_subscription_id',
      },
      active: {
        type: DataTypes.BOOLEAN,
        allowNull: false,
        defaultValue: false,
      },
      currentPeriodEnd: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 0,
        field: 'current_period_end',
      },
    },
    {
      tableName: 'subscriptions',
      underscored: true,
      indexes: [{ unique: true, fields: ['user_id'] }],
    }
  );
};

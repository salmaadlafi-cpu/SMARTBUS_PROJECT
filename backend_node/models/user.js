const { DataTypes } = require('sequelize');

module.exports = (sequelize) => {
  return sequelize.define(
    'User',
    {
      id: {
        type: DataTypes.UUID,
        defaultValue: DataTypes.UUIDV4,
        primaryKey: true,
      },
      email: {
        type: DataTypes.STRING(180),
        allowNull: false,
        unique: true,
        validate: { isEmail: true },
      },
      passwordHash: {
        type: DataTypes.STRING(255),
        allowNull: true,
        field: 'password_hash',
      },
      role: {
        type: DataTypes.STRING(40),
        allowNull: false,
        defaultValue: 'passenger',
      },
      fcmToken: {
        type: DataTypes.TEXT,
        allowNull: true,
        field: 'fcm_token',
      },
    },
    {
      tableName: 'users',
      underscored: true,
    }
  );
};

export const errorHandler = (err, _req, res, _next) => {
  let status = err.statusCode || 500;
  let message = err.message || 'Server error';

  // MongoDB / Mongoose errors
  if (err.code === 11000) {
    status = 409;
    const key = Object.keys(err.keyPattern || err.keyValue || {})[0] || 'Record';
    message = `${key} already exists`;
  } else if (err.name === 'ValidationError') {
    status = 400;
    const first = Object.values(err.errors || {})[0];
    message = first?.message || 'Invalid request data';
  } else if (err.name === 'CastError') {
    status = 400;
    message = 'Invalid ID format';
  } else if (err.code === 'P2025') {
    status = 404;
    message = 'Record not found';
  }

  res.status(status).json({ message });
};

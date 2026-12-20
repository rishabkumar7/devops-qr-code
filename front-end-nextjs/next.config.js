/** @type {import('next').NextConfig} */
const nextConfig = {
  // Static files for S3 when STATIC_EXPORT=true; normal server build for Docker otherwise
  output: process.env.STATIC_EXPORT === "true" ? "export" : undefined,
}

module.exports = nextConfig

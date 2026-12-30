const no = () => { throw new Error('Not available on Cloudflare'); };
export const Pool = no, types = { setTypeParser() {} }; export default { Pool, types };

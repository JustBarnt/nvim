-- lemminx reads schemas from a catalog built out of Visual Studio's schema cache and Brent's own schema folders
-- (lua/utils/xml.lua), rebuilt on every start so a new schema needs no config change.
return {
  settings = {
    xml = {
      catalogs = Utils.xml.catalogs(),
      validation = {
        filters = Utils.xml.validation_filters(),
      },
    },
  },
  before_init = function()
    Utils.xml.on_lemminx_start()
  end,
  on_attach = function(_, buf)
    Utils.xml.check_buffer(buf)
  end,
}

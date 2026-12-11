migrate(app=>{const c=app.findCollectionByNameOrId('driver_licenses');c.fields.getByName('number').max=30;app.save(c);});

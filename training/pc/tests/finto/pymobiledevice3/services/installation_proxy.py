class InstallationProxyService:
    def __init__(self, lockdown): pass
    async def get_apps(self, application_type="Any"):
        return {"com.kdt.livecontainer.X": {"CFBundleExecutable": "LiveContainer"}, "com.altro": {"CFBundleExecutable": "Altro"}}
    async def close(self): pass

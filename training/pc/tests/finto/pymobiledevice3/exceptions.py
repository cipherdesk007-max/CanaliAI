class PyMobileDevice3Exception(Exception): pass
class PasswordRequiredError(PyMobileDevice3Exception): pass
class PasscodeRequiredError(PyMobileDevice3Exception): pass
class PairingDialogResponsePendingError(PyMobileDevice3Exception): pass
class UserDeniedPairingError(PyMobileDevice3Exception): pass
class ConnectionTerminatedError(PyMobileDevice3Exception): pass
class AfcException(PyMobileDevice3Exception, OSError):
    def __init__(self, message, status=None, filename=None):
        OSError.__init__(self, status, message)
        self.status, self.filename = status, filename
class AfcFileNotFoundError(AfcException): pass
